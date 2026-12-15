//! Performance & system-load guard with hysteresis and cooldown auto-resume.
//!
//! Monitors both aggregate CPU utilization and actual GPU wallpaper frame rate.
//! When sustained overload or low FPS is detected (common on integrated laptop GPUs),
//! rendering pauses cleanly to ~0% and resumes automatically once load drops.

use std::time::{Duration, Instant};

const WARMUP_GRACE: Duration = Duration::from_secs(3);
const CPU_PAUSE_HOLD: Duration = Duration::from_secs(3);
const GPU_PAUSE_HOLD: Duration = Duration::from_millis(3500);
const CPU_RESUME_HOLD: Duration = Duration::from_secs(4);
const HEALTHY_RESET_HOLD: Duration = Duration::from_secs(10);
const COOLDOWN_STEPS_SECS: [u64; 3] = [12, 20, 30];

#[derive(Debug, Clone, Copy)]
pub struct PerformancePolicy {
    pub enabled: bool,
    pub max_cpu_percent: f32,
    pub min_fps: f32,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum ThrottledBy {
    CpuLoad,
    GpuPerformance,
}

pub struct PerformanceGuard {
    measured_fps: f32,
    avg_frame_ms: f32,
    last_cpu_load: Option<f32>,

    throttled_by: Option<ThrottledBy>,
    throttled_since: Option<Instant>,
    last_resumed_at: Option<Instant>,
    warmup_until: Instant,

    high_cpu_since: Option<Instant>,
    low_fps_since: Option<Instant>,
    cool_cpu_since: Option<Instant>,

    cooldown_level: usize,
    has_frame_samples: bool,
}

impl PerformanceGuard {
    pub fn new(now: Instant) -> Self {
        Self {
            measured_fps: 0.0,
            avg_frame_ms: 0.0,
            last_cpu_load: None,
            throttled_by: None,
            throttled_since: None,
            last_resumed_at: None,
            warmup_until: now + WARMUP_GRACE,
            high_cpu_since: None,
            low_fps_since: None,
            cool_cpu_since: None,
            cooldown_level: 0,
            has_frame_samples: false,
        }
    }

    pub fn measured_fps(&self) -> f32 {
        self.measured_fps
    }

    pub fn last_cpu_load(&self) -> Option<f32> {
        self.last_cpu_load
    }

    /// Resets transient overload/cooldown state (e.g. after switching shaders or render scale).
    pub fn reset(&mut self, now: Instant) {
        self.measured_fps = 0.0;
        self.avg_frame_ms = 0.0;
        self.throttled_by = None;
        self.throttled_since = None;
        self.last_resumed_at = None;
        self.warmup_until = now + WARMUP_GRACE;
        self.high_cpu_since = None;
        self.low_fps_since = None;
        self.cool_cpu_since = None;
        self.cooldown_level = 0;
        self.has_frame_samples = false;
    }

    /// Records a completed wallpaper frame's render wall time and inter-frame delta.
    pub fn record_frame(&mut self, render_ms: f32, frame_dt_s: f32, _now: Instant) {
        let clamped_dt = frame_dt_s.clamp(0.001, 2.0);
        let inst_fps = 1.0 / clamped_dt;

        if !self.has_frame_samples {
            self.measured_fps = inst_fps;
            self.avg_frame_ms = render_ms.max(0.0);
            self.has_frame_samples = true;
        } else {
            let alpha = 0.2;
            self.measured_fps += (inst_fps - self.measured_fps) * alpha;
            self.avg_frame_ms += (render_ms.max(0.0) - self.avg_frame_ms) * alpha;
        }
    }

    /// Evaluates whether rendering should currently be throttled due to high CPU/GPU load.
    pub fn evaluate(
        &mut self,
        policy: PerformancePolicy,
        cpu_percent: Option<f32>,
        is_rendering_active: bool,
        now: Instant,
    ) -> bool {
        if let Some(cpu) = cpu_percent {
            self.last_cpu_load = Some(cpu);
        }

        if !policy.enabled {
            self.throttled_by = None;
            self.throttled_since = None;
            self.high_cpu_since = None;
            self.low_fps_since = None;
            self.cool_cpu_since = None;
            return false;
        }

        // Handle active pause & auto-resume conditions first.
        if let Some(reason) = self.throttled_by {
            match reason {
                ThrottledBy::CpuLoad => {
                    let resume_threshold = (policy.max_cpu_percent - 15.0).max(20.0);
                    let is_cool = cpu_percent.is_some_and(|c| c <= resume_threshold);
                    if is_cool {
                        let start = *self.cool_cpu_since.get_or_insert(now);
                        if now.duration_since(start) >= CPU_RESUME_HOLD {
                            self.resume_from_throttle(now, false);
                            return false;
                        }
                    } else {
                        self.cool_cpu_since = None;
                    }
                    return true;
                }
                ThrottledBy::GpuPerformance => {
                    let cooldown = Duration::from_secs(COOLDOWN_STEPS_SECS[self.cooldown_level]);
                    let elapsed = self
                        .throttled_since
                        .map(|t| now.duration_since(t) >= cooldown)
                        .unwrap_or(true);
                    let cpu_ok = cpu_percent
                        .map(|c| c < (policy.max_cpu_percent - 10.0).max(25.0))
                        .unwrap_or(true);

                    if elapsed && cpu_ok {
                        self.resume_from_throttle(now, true);
                        return false;
                    }
                    return true;
                }
            }
        }

        // Reset escalating cooldown once rendering stays healthy past HEALTHY_RESET_HOLD.
        if self.cooldown_level > 0 {
            if let Some(resumed) = self.last_resumed_at {
                if now.duration_since(resumed) >= HEALTHY_RESET_HOLD
                    && self.high_cpu_since.is_none()
                    && self.low_fps_since.is_none()
                {
                    self.cooldown_level = 0;
                }
            }
        }

        // 1. Check sustained high system CPU load.
        let cpu_overloaded = cpu_percent.is_some_and(|c| c >= policy.max_cpu_percent);
        if cpu_overloaded {
            let start = *self.high_cpu_since.get_or_insert(now);
            if now.duration_since(start) >= CPU_PAUSE_HOLD {
                self.enter_throttle(ThrottledBy::CpuLoad, now);
                return true;
            }
        } else {
            self.high_cpu_since = None;
        }

        // 2. Check sustained GPU FPS drop (only when actively rendering and past warm-up).
        let max_frame_ms = 1000.0 / policy.min_fps.max(1.0);
        let gpu_overloaded = is_rendering_active
            && now >= self.warmup_until
            && self.has_frame_samples
            && (self.measured_fps < policy.min_fps || self.avg_frame_ms > max_frame_ms);

        if gpu_overloaded {
            let start = *self.low_fps_since.get_or_insert(now);
            if now.duration_since(start) >= GPU_PAUSE_HOLD {
                self.enter_throttle(ThrottledBy::GpuPerformance, now);
                return true;
            }
        } else {
            self.low_fps_since = None;
        }

        false
    }

    fn enter_throttle(&mut self, reason: ThrottledBy, now: Instant) {
        if reason == ThrottledBy::GpuPerformance {
            if let Some(resumed) = self.last_resumed_at {
                if now.duration_since(resumed) < HEALTHY_RESET_HOLD {
                    self.cooldown_level =
                        (self.cooldown_level + 1).min(COOLDOWN_STEPS_SECS.len() - 1);
                }
            }
        }
        self.throttled_by = Some(reason);
        self.throttled_since = Some(now);
        self.high_cpu_since = None;
        self.low_fps_since = None;
        self.cool_cpu_since = None;
    }

    fn resume_from_throttle(&mut self, now: Instant, is_gpu: bool) {
        self.throttled_by = None;
        self.throttled_since = None;
        self.last_resumed_at = Some(now);
        self.warmup_until = now + WARMUP_GRACE;
        self.high_cpu_since = None;
        self.low_fps_since = None;
        self.cool_cpu_since = None;
        if is_gpu {
            self.has_frame_samples = false;
            self.measured_fps = 0.0;
            self.avg_frame_ms = 0.0;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn default_policy() -> PerformancePolicy {
        PerformancePolicy {
            enabled: true,
            max_cpu_percent: 75.0,
            min_fps: 15.0,
        }
    }

    #[test]
    fn brief_cpu_spike_does_not_pause() {
        let t0 = Instant::now();
        let mut guard = PerformanceGuard::new(t0);
        assert!(!guard.evaluate(default_policy(), Some(90.0), true, t0 + Duration::from_secs(1)));
        assert!(!guard.evaluate(default_policy(), Some(40.0), true, t0 + Duration::from_secs(2)));
        assert!(!guard.evaluate(default_policy(), Some(90.0), true, t0 + Duration::from_secs(4)));
    }

    #[test]
    fn sustained_cpu_overload_pauses_and_hysteresis_resumes() {
        let t0 = Instant::now();
        let mut guard = PerformanceGuard::new(t0);
        let p = default_policy();

        assert!(!guard.evaluate(p, Some(82.0), true, t0));
        assert!(!guard.evaluate(p, Some(84.0), true, t0 + Duration::from_secs(2)));
        assert!(guard.evaluate(p, Some(85.0), true, t0 + Duration::from_secs(3)));

        // 65% is below 75% but above hysteresis resume threshold (60%), so stay paused.
        assert!(guard.evaluate(p, Some(65.0), false, t0 + Duration::from_secs(6)));

        // Drop below 60% and hold for 4s -> auto-resumes.
        assert!(guard.evaluate(p, Some(50.0), false, t0 + Duration::from_secs(7)));
        assert!(!guard.evaluate(p, Some(48.0), false, t0 + Duration::from_secs(11)));
    }

    #[test]
    fn sustained_low_fps_pauses_and_cooldown_resumes() {
        let t0 = Instant::now();
        let mut guard = PerformanceGuard::new(t0);
        let p = default_policy();

        // Feed 8 FPS frames (125ms delta) past warm-up.
        for s in 1..=8 {
            let now = t0 + Duration::from_secs(s);
            guard.record_frame(110.0, 0.125, now);
            let paused = guard.evaluate(p, Some(30.0), true, now);
            if s < 7 {
                assert!(!paused, "should not pause before warmup + hold at s={s}");
            } else {
                assert!(paused, "should pause after sustained low FPS at s={s}");
            }
        }

        // Still paused during 12s cooldown, resumes at +12s.
        assert!(guard.evaluate(p, Some(30.0), false, t0 + Duration::from_secs(15)));
        assert!(!guard.evaluate(p, Some(30.0), false, t0 + Duration::from_secs(20)));
    }

    #[test]
    fn reset_clears_throttle_state_immediately() {
        let t0 = Instant::now();
        let mut guard = PerformanceGuard::new(t0);
        let p = default_policy();

        guard.evaluate(p, Some(92.0), true, t0);
        assert!(guard.evaluate(p, Some(92.0), true, t0 + Duration::from_secs(3)));

        guard.reset(t0 + Duration::from_secs(4));
        assert!(!guard.evaluate(p, Some(30.0), true, t0 + Duration::from_secs(4)));
    }
}

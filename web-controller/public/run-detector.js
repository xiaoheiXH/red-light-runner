const STANDARD_GRAVITY = 9.80665;
const TAU = Math.PI * 2;

/**
 * 手机端跑步检测器。
 *
 * 输入只保留手机内部计算所需的运动摘要，不向网络发送原始传感器序列。
 * 状态流：idle -> calibrating -> ready -> running <-> stopped
 */
export class RunningDetector {
  constructor(options = {}) {
    this.windowSeconds = options.windowSeconds ?? 2.8;
    this.calibrationMs = options.calibrationMs ?? 1200;
    this.analysisIntervalMs = options.analysisIntervalMs ?? 50;
    this.startHoldMs = options.startHoldMs ?? 500;
    this.stopHoldMs = options.stopHoldMs ?? 250;
    this.broadStopHoldMs = options.broadStopHoldMs ?? 300;
    this.broadStopDeltaThreshold = options.broadStopDeltaThreshold ?? 1.2;
    this.broadStopAngularThreshold = options.broadStopAngularThreshold ?? 50;
    this.stopRhythmWindowSeconds = options.stopRhythmWindowSeconds ?? 1.45;
    this.stopRhythmTimeoutMs = options.stopRhythmTimeoutMs ?? 1700;
    this.minPeriodSeconds = options.minPeriodSeconds ?? 0.45;
    this.maxPeriodSeconds = options.maxPeriodSeconds ?? 1.35;
    this.setSensitivity(options.sensitivity ?? 1);
    this.reset();
  }

  setSensitivity(gain) {
    this.gain = Number.isFinite(gain) ? Math.max(0.6, Math.min(1.8, gain)) : 1;
  }

  reset() {
    this.samples = [];
    this.gravity = null;
    this.gravityReady = false;
    this.unitScale = null;
    this.lastSampleAt = null;
    this.lastRawAcceleration = null;
    this.lastAnalysisAt = 0;
    this.calibrationStartedAt = 0;
    this.calibratingUntil = 0;
    this.calibrationGravity = [0, 0, 0];
    this.calibrationCount = 0;
    this.state = "idle";
    this.running = false;
    this.candidateSince = null;
    this.lastActivityAt = null;
    this.stillSince = null;
    this.broadStopSince = null;
    this.lastRhythmAt = null;
    this.lastInactiveAt = null;
    this.stopReason = null;
    this.stepCount = 0;
    this.lastStepAt = null;
    this.snapshotData = {
      state: "idle",
      running: false,
      confidence: 0,
      cadenceHz: 0,
      periodicity: 0,
      motionRms: 0,
      angularRms: 0,
      stillForMs: 0,
      calibrationProgress: 0,
      sampleCount: 0,
      stepCount: 0,
      stopReason: null,
    };
  }

  beginCalibration(now) {
    this.reset();
    this.state = "calibrating";
    this.calibrationStartedAt = now;
    this.calibratingUntil = now + this.calibrationMs;
    this.snapshotData = {
      ...this.snapshotData,
      state: "calibrating",
      calibrationProgress: 0,
    };
  }

  addMotion(event, now) {
    const included = event.accelerationIncludingGravity;
    if (!included) return;

    let x = Number(included.x);
    let y = Number(included.y);
    let z = Number(included.z);
    if (![x, y, z].every(Number.isFinite)) return;

    if (this.unitScale === null) {
      const rawMagnitude = Math.hypot(x, y, z);
      this.unitScale = rawMagnitude > 0 && rawMagnitude < 3 ? STANDARD_GRAVITY : 1;
    }
    x *= this.unitScale;
    y *= this.unitScale;
    z *= this.unitScale;

    if (this.state === "calibrating") {
      this.calibrationGravity[0] += x;
      this.calibrationGravity[1] += y;
      this.calibrationGravity[2] += z;
      this.calibrationCount += 1;
      return;
    }

    if (this.state === "idle") {
      return;
    }

    const deltaMotion = this.lastRawAcceleration === null
      ? 0
      : Math.hypot(
          x - this.lastRawAcceleration[0],
          y - this.lastRawAcceleration[1],
          z - this.lastRawAcceleration[2],
        );
    this.lastRawAcceleration = [x, y, z];

    if (!this.gravityReady) {
      this.gravity = [x, y, z];
      this.gravityReady = true;
    } else {
      const dt = this.lastSampleAt === null
        ? 1 / 60
        : Math.min(0.1, Math.max(0.005, (now - this.lastSampleAt) / 1000));
      const alpha = 1 - Math.exp(-dt / 0.85);
      this.gravity[0] += (x - this.gravity[0]) * alpha;
      this.gravity[1] += (y - this.gravity[1]) * alpha;
      this.gravity[2] += (z - this.gravity[2]) * alpha;
    }

    const linearX = x - this.gravity[0];
    const linearY = y - this.gravity[1];
    const linearZ = z - this.gravity[2];
    const motion = Math.min(30, Math.hypot(linearX, linearY, linearZ));

    const rotation = event.rotationRate;
    const angular = rotation
      ? Math.min(
          720,
          Math.hypot(
            finiteOrZero(rotation.alpha),
            finiteOrZero(rotation.beta),
            finiteOrZero(rotation.gamma),
          ),
        )
      : 0;

    if (this.lastSampleAt !== null && now - this.lastSampleAt < 8) {
      return;
    }

    this.samples.push({ t: now, motion, angular, deltaMotion });
    this.lastSampleAt = now;
    this.prune(now);
  }

  analyze(now) {
    if (this.state === "calibrating") {
      const progress = clamp01((now - this.calibrationStartedAt) / this.calibrationMs);
      this.snapshotData.calibrationProgress = progress;
      if (now < this.calibratingUntil) {
        return this.getSnapshot(now);
      }
      this.finishCalibration(now);
    }

    if (this.state === "idle") {
      return this.getSnapshot(now);
    }

    if (now - this.lastAnalysisAt < this.analysisIntervalMs) {
      return this.getSnapshot(now);
    }
    this.lastAnalysisAt = now;

    const recentWindowMs = 150;
    const recent = this.samples.filter((sample) => now - sample.t <= recentWindowMs);
    const recentMotionRms = rms(recent.map((sample) => sample.motion));
    // Scale the evidence at analysis time. Retain gravity calibration and a
    // consistent sample history when a player adjusts the slider mid-session.
    const recentAngularRms = this.gain * rms(recent.map((sample) => sample.angular));
    const recentDeltaMotionRms = this.gain * rms(recent.map((sample) => sample.deltaMotion));
    // A weak or absent gyro must not cancel a clear, periodic arm swing.
    // Normalize by the actual sample rate (different on 30/60/100 Hz phones).
    const hz = recent.length > 1 ? 1000 * (recent.length - 1) / (recent.at(-1).t - recent[0].t) : 0;
    const linearSwing = (this.gain > 1 || recentAngularRms < 1)
      && this.gain * recentMotionRms >= 0.86 && recentDeltaMotionRms * hz > 5;
    const still = recent.length >= 3
      && !linearSwing
      && recentDeltaMotionRms < 0.64
      && recentAngularRms < 28.0;
    const broadStopQuiet = recent.length >= 3
      && recentDeltaMotionRms < this.broadStopDeltaThreshold
      && recentAngularRms < this.broadStopAngularThreshold;

    if (still) {
      if (this.stillSince === null) this.stillSince = now;
    } else {
      this.stillSince = null;
    }

    const windowStart = now - this.windowSeconds * 1000;
    const windowSamples = this.samples.filter((sample) => sample.t >= windowStart);
    const duration = windowSamples.length > 1
      ? (windowSamples.at(-1).t - windowSamples[0].t) / 1000
      : 0;

    let periodicity = 0;
    let period = 0;
    let motionRms = 0;
    let angularRms = 0;
    let periodic = false;
    let recentRhythm = false;

    if (duration >= 1.35) {
      const motionSeries = resample(windowSamples, "motion", 50);
      const angularSeries = resample(windowSamples, "angular", 50);
      const motionPeriodic = bestPeriodicity(motionSeries, 50, this);
      const angularPeriodic = bestPeriodicity(angularSeries, 50, this);
      motionRms = this.gain * rms(motionSeries);
      angularRms = this.gain * rms(angularSeries);
      const motionCorrelation = Math.max(0, motionPeriodic.correlation);
      const angularCorrelation = Math.max(0, angularPeriodic.correlation);
      periodicity = motionCorrelation * 0.65 + angularCorrelation * 0.35;
      period = motionPeriodic.correlation >= angularPeriodic.correlation
        ? motionPeriodic.period
        : angularPeriodic.period;

      const motionScore = clamp01(motionRms / 1.7);
      const angularScore = clamp01(angularRms / 38);
      periodic = (
        (motionCorrelation >= 0.34 || angularCorrelation >= 0.4)
        && motionRms >= 0.5
        && (angularRms >= 4 || motionRms >= 1.2
          || (angularRms < 1 && motionRms >= 0.68 && motionCorrelation >= 0.55))
      );
      this.snapshotData.confidence = clamp01(
        periodicity * 0.58
        + motionScore * 0.27
        + angularScore * 0.15,
      );
    } else {
      this.snapshotData.confidence = 0;
    }

    const stopWindowSamples = this.samples.filter(
      (sample) => sample.t >= now - this.stopRhythmWindowSeconds * 1000,
    );
    const stopWindowDuration = stopWindowSamples.length > 1
      ? (stopWindowSamples.at(-1).t - stopWindowSamples[0].t) / 1000
      : 0;
    if (stopWindowDuration >= 1.15) {
      const stopMotionSeries = resample(stopWindowSamples, "motion", 50);
      const stopAngularSeries = resample(stopWindowSamples, "angular", 50);
      const stopMotionPeriodic = bestPeriodicity(stopMotionSeries, 50, this);
      const stopAngularPeriodic = bestPeriodicity(stopAngularSeries, 50, this);
      const stopRawMotionRms = this.gain * rms(stopWindowSamples.map((sample) => sample.motion));
      recentRhythm = (
        (
          stopMotionPeriodic.correlation >= 0.28
          || stopAngularPeriodic.correlation >= 0.32
        )
        && stopRawMotionRms >= 0.75
      );
    }

    if (!this.running) {
      if (periodic) {
        if (this.candidateSince === null) this.candidateSince = now;
        if (now - this.candidateSince >= this.startHoldMs) {
          this.running = true;
          this.state = "running";
          this.stopReason = null;
          this.lastActivityAt = now;
          this.lastRhythmAt = now;
          this.broadStopSince = null;
        }
      } else {
        this.candidateSince = null;
      }
    } else {
      if (recentRhythm) {
        this.lastRhythmAt = now;
      }

      if (still && this.stillSince !== null && now - this.stillSince >= this.stopHoldMs) {
        this.endRun(now, "still");
      } else if (broadStopQuiet && !recentRhythm) {
        if (this.broadStopSince === null) this.broadStopSince = now;
        if (now - this.broadStopSince >= this.broadStopHoldMs) {
          this.endRun(now, "quiet_release");
        }
      } else {
        this.broadStopSince = null;
      }

      if (
        this.running
        && !recentRhythm
        && this.lastRhythmAt !== null
        && now - this.lastRhythmAt >= this.stopRhythmTimeoutMs
      ) {
        this.endRun(now, "rhythm_lost");
      }
      if (this.running && periodic) {
        this.lastActivityAt = now;
      }
    }

    if (this.running && period > 0) {
      if (this.lastStepAt === null || now - this.lastStepAt >= period * 1000 * 0.8) {
        this.stepCount += 1;
        this.lastStepAt = now;
      }
    }

    this.snapshotData = {
      ...this.snapshotData,
      state: this.state,
      running: this.running,
      confidence: this.snapshotData.confidence,
      cadenceHz: period > 0 ? 1 / period : 0,
      periodicity,
      motionRms,
      angularRms,
      deltaMotionRms: recentDeltaMotionRms,
      calibrationProgress: 1,
      stillForMs: this.stillSince === null ? 0 : Math.max(0, now - this.stillSince),
      sampleCount: this.samples.length,
      stepCount: this.stepCount,
      stopReason: this.stopReason,
    };
    return this.getSnapshot(now);
  }

  forceStop(now, reason = "forced") {
    if (this.state !== "running") {
      return this.getSnapshot(now);
    }
    this.endRun(now, reason);
    return this.getSnapshot(now);
  }

  finishCalibration(now) {
    if (this.calibrationCount > 0) {
      this.gravity = this.calibrationGravity.map(
        (value) => value / this.calibrationCount,
      );
      this.gravityReady = true;
    } else {
      this.gravity = [0, 0, STANDARD_GRAVITY];
      this.gravityReady = true;
    }
    this.samples = [];
    this.lastSampleAt = null;
    this.lastAnalysisAt = now;
    this.state = "ready";
    this.candidateSince = null;
    this.lastActivityAt = now;
    this.snapshotData = {
      ...this.snapshotData,
      state: "ready",
      confidence: 0,
      calibrationProgress: 1,
    };
  }

  endRun(now, reason) {
    this.running = false;
    this.state = "stopped";
    this.candidateSince = null;
    this.lastInactiveAt = now;
    this.stopReason = reason;
    this.broadStopSince = null;
    this.lastRhythmAt = null;
    this.snapshotData = {
      ...this.snapshotData,
      state: "stopped",
      running: false,
      stopReason: reason,
    };
  }

  prune(now) {
    const oldest = now - (this.windowSeconds + 0.4) * 1000;
    while (this.samples.length > 0 && this.samples[0].t < oldest) {
      this.samples.shift();
    }
  }

  getSnapshot(now) {
    return {
      ...this.snapshotData,
      stillForMs: this.stillSince === null
        ? 0
        : Math.max(0, now - this.stillSince),
      sampleCount: this.samples.length,
      stepCount: this.stepCount,
      stopReason: this.stopReason,
    };
  }
}


function resample(samples, key, hz) {
  if (samples.length < 2) {
    return new Float32Array();
  }
  const count = Math.floor((samples.at(-1).t - samples[0].t) / (1000 / hz)) + 1;
  if (count < 2) {
    return new Float32Array();
  }

  const values = new Float32Array(count);
  let cursor = 0;
  for (let index = 0; index < count; index += 1) {
    const time = samples[0].t + index * (1000 / hz);
    while (cursor + 1 < samples.length && samples[cursor + 1].t <= time) {
      cursor += 1;
    }
    values[index] = samples[cursor][key];
  }

  let mean = 0;
  for (const value of values) mean += value;
  mean /= count;
  for (let index = 0; index < count; index += 1) {
    values[index] -= mean;
  }
  return smooth(values, Math.max(3, Math.round(hz * 0.045)));
}


function smooth(values, windowSize) {
  const half = Math.floor(windowSize / 2);
  const result = new Float32Array(values.length);
  for (let index = 0; index < values.length; index += 1) {
    let sum = 0;
    let count = 0;
    for (
      let cursor = Math.max(0, index - half);
      cursor <= Math.min(values.length - 1, index + half);
      cursor += 1
    ) {
      sum += values[cursor];
      count += 1;
    }
    result[index] = sum / Math.max(1, count);
  }
  return result;
}


function bestPeriodicity(values, hz, detector) {
  const minLag = Math.round(detector.minPeriodSeconds * hz);
  const maxLag = Math.round(detector.maxPeriodSeconds * hz);
  let bestCorrelation = -1;
  let bestLag = 0;

  for (let lag = minLag; lag <= Math.min(maxLag, values.length - 2); lag += 1) {
    const correlation = normalizedCorrelation(values, lag);
    if (correlation > bestCorrelation) {
      bestCorrelation = correlation;
      bestLag = lag;
    }
  }

  return {
    correlation: bestCorrelation,
    period: bestLag > 0 ? bestLag / hz : 0,
  };
}


function normalizedCorrelation(values, lag) {
  let dot = 0;
  let leftEnergy = 0;
  let rightEnergy = 0;
  const end = values.length - lag;
  for (let index = 0; index < end; index += 1) {
    const left = values[index];
    const right = values[index + lag];
    dot += left * right;
    leftEnergy += left * left;
    rightEnergy += right * right;
  }
  const denominator = Math.sqrt(leftEnergy * rightEnergy);
  return denominator > 1e-8 ? dot / denominator : 0;
}


function rms(values) {
  if (values.length === 0) return 0;
  let sum = 0;
  for (const value of values) sum += value * value;
  return Math.sqrt(sum / values.length);
}


function finiteOrZero(value) {
  const numeric = Number(value);
  return Number.isFinite(numeric) ? numeric : 0;
}


function clamp01(value) {
  return Math.min(1, Math.max(0, value));
}


export const detectorMath = {
  bestPeriodicity,
  normalizedCorrelation,
  resample,
  rms,
  TAU,
};

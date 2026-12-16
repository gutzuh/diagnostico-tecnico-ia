# Deterministic robust-baseline detector. This is not a trained model or an autonomous diagnosis.
module AnomalyDetector
  METRICS = {
    "temperature" => { unit: "°C", absolute_limit: 85.0, minimum_scale: 1.0 },
    "vibration" => { unit: "mm/s", absolute_limit: 10.0, minimum_scale: 0.5 },
    "current" => { unit: "A", absolute_limit: 20.0, minimum_scale: 1.0 }
  }.freeze
  MIN_BASELINE = 5
  ROBUST_Z_LIMIT = 3.5

  module_function

  def analyze(value:, metric:, baseline:)
    config = METRICS[metric]
    raise ArgumentError, "Unsupported metric; use #{METRICS.keys.join(', ')}" unless config
    raise ArgumentError, "Value must be finite" unless value.is_a?(Numeric) && value.finite?

    samples = baseline.select { |sample| sample.is_a?(Numeric) && sample.finite? }
    median = samples.empty? ? nil : percentile_median(samples)
    mad = median.nil? ? nil : percentile_median(samples.map { |sample| (sample - median).abs })
    scale = mad.nil? ? nil : [mad * 1.4826, config[:minimum_scale]].max
    robust_z = scale.nil? ? nil : (value - median).abs / scale
    absolute_limit_hit = value > config[:absolute_limit]
    enough_baseline = samples.length >= MIN_BASELINE
    statistical_anomaly = enough_baseline && robust_z > ROBUST_Z_LIMIT
    anomalous = absolute_limit_hit || statistical_anomaly

    reasons = []
    reasons << "reading exceeded the demo engineering limit of #{config[:absolute_limit]} #{config[:unit]}" if absolute_limit_hit
    reasons << "reading differs from the recent median by #{robust_z.round(2)} robust deviations" if statistical_anomaly
    reasons << "not enough historical samples for statistical comparison (#{samples.length}/#{MIN_BASELINE})" unless enough_baseline

    {
      anomalous: anomalous,
      metric: metric,
      value: value,
      unit: config[:unit],
      confidence: enough_baseline ? (anomalous ? "medium" : "low") : "insufficient",
      method: "median_and_mad_baseline_v1",
      baseline: { sample_count: samples.length, median: median&.round(3), mad: mad&.round(3), robust_deviation_score: robust_z&.round(3) },
      evidence: reasons,
      recommendation: anomalous ? "Review the equipment trend and inspect it using approved maintenance procedures; this signal is not a confirmed fault." : "Continue monitoring; no anomaly was established by this baseline."
    }
  end

  def percentile_median(values)
    ordered = values.sort
    middle = ordered.length / 2
    ordered.length.odd? ? ordered[middle].to_f : (ordered[middle - 1] + ordered[middle]) / 2.0
  end
end

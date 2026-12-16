require "minitest/autorun"
require_relative "../anomaly_detector"

class AnomalyDetectorTest < Minitest::Test
  def test_flags_reading_that_exceeds_engineering_limit
    result = AnomalyDetector.analyze(value: 92.0, metric: "temperature", baseline: [60, 61, 59, 60, 62, 60])
    assert result[:anomalous]
    assert_includes result[:evidence].join(" "), "engineering limit"
    assert_equal "°C", result[:unit]
  end

  def test_detects_a_statistical_outlier_and_explains_baseline
    result = AnomalyDetector.analyze(value: 75.0, metric: "temperature", baseline: [60, 61, 59, 60, 62, 60])
    assert result[:anomalous]
    assert_equal 6, result[:baseline][:sample_count]
    assert_equal "median_and_mad_baseline_v1", result[:method]
  end

  def test_does_not_claim_anomaly_without_enough_baseline
    result = AnomalyDetector.analyze(value: 70.0, metric: "temperature", baseline: [60, 61])
    refute result[:anomalous]
    assert_equal "insufficient", result[:confidence]
  end

  def test_rejects_unknown_metrics_and_non_finite_values
    assert_raises(ArgumentError) { AnomalyDetector.analyze(value: 1.0, metric: "pressure", baseline: []) }
    assert_raises(ArgumentError) { AnomalyDetector.analyze(value: Float::NAN, metric: "current", baseline: []) }
  end
end

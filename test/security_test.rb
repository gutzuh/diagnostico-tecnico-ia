require "minitest/autorun"
require_relative "../security"

class RequestSecurityTest < Minitest::Test
  def test_accepts_only_matching_bearer_token
    assert RequestSecurity.valid_bearer_token?("Bearer demo-secret", "demo-secret")
    refute RequestSecurity.valid_bearer_token?(nil, "demo-secret")
    refute RequestSecurity.valid_bearer_token?("Basic demo-secret", "demo-secret")
    refute RequestSecurity.valid_bearer_token?("Bearer wrong", "demo-secret")
    refute RequestSecurity.valid_bearer_token?("Bearer demo-secret", "")
  end

  def test_detects_oversized_content_length_and_chunked_body
    assert RequestSecurity.oversized?(20_000, 0)
    assert RequestSecurity.oversized?("20000", 0)
    assert RequestSecurity.oversized?(nil, 20_000)
    refute RequestSecurity.oversized?(100, 100)
    refute RequestSecurity.oversized?("100", 100)
  end
end

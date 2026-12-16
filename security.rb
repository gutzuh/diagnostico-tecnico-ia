require "openssl"

module RequestSecurity
  module_function

  def valid_bearer_token?(header, expected_token)
    return false if expected_token.nil? || expected_token.empty?
    return false unless header&.start_with?("Bearer ")

    supplied = header.delete_prefix("Bearer ")
    return false if supplied.empty? || supplied.bytesize != expected_token.bytesize

    OpenSSL.fixed_length_secure_compare(supplied, expected_token)
  end

  def oversized?(content_length, body_bytes, limit: 16 * 1024)
    (content_length && content_length.to_i > limit) || body_bytes > limit
  end
end

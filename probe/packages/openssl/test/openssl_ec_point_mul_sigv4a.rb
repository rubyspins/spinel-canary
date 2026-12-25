# SigV4a (aws-sigv4) derives its key as below: Group#generator, Point#mul,
# an ECPrivateKey built from an OctetString and explicit [0] and [1] tags,
# read back through EC.new(der). The bytes must equal CRuby's.
require "openssl"

d = 0x2f3ba1b7c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e
group = OpenSSL::PKey::EC::Group.new("prime256v1")
pub = group.generator.mul(d)
puts pub.to_octet_string(:uncompressed).unpack1("H*")
bytes = []
n = d
while n > 0
  bytes << (n & 0xff)
  n >>= 8
end
der = OpenSSL::ASN1::Sequence([
  OpenSSL::ASN1::Integer(OpenSSL::BN.new(1)),
  OpenSSL::ASN1::OctetString(bytes.reverse.pack("C*")),
  OpenSSL::ASN1::ASN1Data.new([OpenSSL::ASN1::ObjectId("prime256v1")], 0, :CONTEXT_SPECIFIC),
  OpenSSL::ASN1::ASN1Data.new([OpenSSL::ASN1::BitString(pub.to_octet_string(:uncompressed))], 1, :CONTEXT_SPECIFIC)
]).to_der
puts der.unpack1("H*")
ec = OpenSSL::PKey::EC.new(der)
puts ec.dsa_verify_asn1(OpenSSL::Digest::SHA256.digest("hello"), ec.dsa_sign_asn1(OpenSSL::Digest::SHA256.digest("hello")))
puts group.generator.mul(1).to_octet_string(:uncompressed) == group.generator.to_octet_string(:uncompressed)
puts OpenSSL::ASN1::OctetString("\x00ab".b).to_der.unpack1("H*")

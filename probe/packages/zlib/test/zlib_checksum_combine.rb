# The checksum of two strings joined, from each one's checksum and the length
# of the second; and crc32 over lengths on both sides of the 24 KB from which
# it runs in three lanes where the CPU has a CRC instruction.
require "zlib"

a = "hello " * 1000
b = "world"
p Zlib.crc32_combine(Zlib.crc32(a), Zlib.crc32(b), b.bytesize) == Zlib.crc32(a + b)
p Zlib.adler32_combine(Zlib.adler32(a), Zlib.adler32(b), b.bytesize) == Zlib.adler32(a + b)
p Zlib.crc32_combine(1, 2, 0), Zlib.adler32_combine(1, 2, 0)
p Zlib.crc32_combine(0xffffffff, 0x12345678, 1 << 40)
p Zlib.adler32_combine(0xfff0fff0, 0xfff0fff0, 65_520), Zlib.adler32_combine(1, 2, -1)
begin
  Zlib.crc32_combine(1 << 64, 1, 1)
rescue RangeError => e
  puts e.message
end

data = Array.new(80_000) { |i| (i * i + i / 7) & 255 }.pack("C*")
[7, 8, 24_575, 24_576, 24_577, 49_151, 49_159, 79_999, 80_000].each do |n|
  s = data.byteslice(0, n)
  half = n / 3
  whole = Zlib.crc32(s)
  parts = Zlib.crc32(s.byteslice(half, n), Zlib.crc32(s.byteslice(0, half)))
  p [n, whole, parts == whole, Zlib.crc32(data.byteslice(1, n - 1))]
end

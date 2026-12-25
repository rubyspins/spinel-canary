require "net/http"
require "time"

timestamp = Time.utc(2000, 1, 2, 3, 4, 5)
puts timestamp.xmlschema
puts timestamp.iso8601(3)
puts Time.xmlschema("2000-01-02T03:04:05Z").utc.iso8601

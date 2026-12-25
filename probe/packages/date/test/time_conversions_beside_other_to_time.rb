# require "time" loads date's Time#to_time, #to_date and #to_datetime. With
# net/http loaded first they were refused as defs under a run-time condition
# (aws-sigv4's presign_url, which requires "time" and calls Time.strptime).
require "net/http"
require "time"

t = Time.strptime("20261216T120000Z", "%Y%m%dT%H%M%S%Z")
puts t.utc.strftime("%Y-%m-%d %H:%M:%S")
puts t.to_time.equal?(t)
puts t.to_date

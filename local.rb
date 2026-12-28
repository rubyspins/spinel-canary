require_relative "check"

spinel, repo, sha = ARGV
abort "Usage: ruby local.rb SPINEL_SHA PROJECT PROJECT_SHA" unless
  Canary::SHA.match?(spinel.to_s) && Canary::GEMS.key?(repo) && Canary::SHA.match?(sha.to_s)
unless ENV["IN_CANARY"]
  version = Canary::GEMS.fetch(repo).fetch("ruby", "4.0")
  system("podman", "build", "--build-arg", "RUBY_VERSION=#{version}", "-t", "localhost/spinel-repro:#{version}", __dir__, exception: true)
  exec("podman", "run", "--rm", "localhost/spinel-repro:#{version}", *ARGV)
end

snapshot = { "fork" => spinel, "gems" => { repo => sha } }
Canary.build(snapshot, "baseline")
build = JSON.parse(File.read("build.json"))
abort build.inspect unless build["status"] == "pass"
ENV.update("PROJECT" => repo, "SPINOFF_PG_URL" => "postgres://spinoff:spinoff@127.0.0.1:5432/spinoff_test",
  "SPIN_JOBS_PG_URL" => "postgres://spinjobs:spinjobs@127.0.0.1:5432/spinjobs_check",
  "SPIN_CAST_PG_URL" => "postgres://postgres:postgres@127.0.0.1:5432/spin_cast_test")
system("bash", "setup.sh", exception: true)
Canary.exercise(repo, snapshot, build.fetch("sha"))
puts File.read("checks.json")
exit JSON.parse(File.read("checks.json")).all? { |r| r["status"] == "pass" }

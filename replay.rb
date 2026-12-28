require_relative "jobs"

module Canary
  CASES = {
    "855c5f019647f09c7ef45c47a0dd4535e5b09670" => %w[spin-jobs spinoff],
    "a7142888b389a836b01f102ce2acc7ad184c694c" => %w[spinoff],
    "05410f9c459c00cb98c62a356762c23bf4b840e0" => %w[spin-road],
    "73b9ab8a388d8026da09d7ee8c20d0b8810f894e" => HISTORY.keys
  }
  def self.replays
    CASES.map do |sha, projects|
      snapshot = { "fork" => sha, "gems" => HISTORY.slice(*projects), "replay" => true }
      builds, checks = jobs(snapshot, ["baseline"], [OS.first])
      { "prefix" => sha[0, 10], "snapshot" => snapshot, "builds" => builds, "checks" => checks }
    end
  end

  def self.expected?(prefix, repo, results)
    return false if results.empty? || results.any? { |r| r["status"] == "infrastructure" }

    failures = results.select { |r| r["status"] == "failure" }
    case prefix
    when "855c5f0196"
      if repo == "spin-jobs"
        failures.any? { |r| r["error"].match?(/(?:Job|ManualClock|Backoff)#initialize.*widened/) }
      else
        failures.any? { |r| r["error"].match?(/sp_String|incompatible pointer/) } &&
          failures.any? { |r| r["command"].end_with?("--rbs") && r["error"].match?(/strict-rbs|widened/) }
      end
    when "a7142888b3"
      failures.any? { |r| r["command"].end_with?("--postgres") && r["error"].match?(/NoMethodError|exec_params/) }
    when "05410f9c45"
      failures.any? { |r| r["command"].end_with?("--rbs") && r["error"].match?(/Hash|conversion/) }
    when "73b9ab8a38"
      GEMS.fetch(repo)["checks"].all? { |cmd| results.any? { |r| r["command"] == cmd && r["status"] == "pass" } }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  if ARGV.empty?
    puts "cases=#{JSON.generate(Canary.replays)}"
  else
    failed = []
    Canary.replays.each do |row|
      row["checks"].each do |check|
        repo = check["project"]
        id = "#{row["prefix"]}-check-baseline-#{check["os"]}-#{repo}"
        file = "results/#{id}/checks.json"
        results = File.exist?(file) ? JSON.parse(File.read(file)) : []
        ok = Canary.expected?(row["prefix"], repo, results)
        puts "#{id}: #{ok ? "confirmed" : "unexpected"}"
        failed << id unless ok
      end
    end
    abort "Unconfirmed: #{failed.join(", ")}" unless failed.empty?
  end
end

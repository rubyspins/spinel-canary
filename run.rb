require_relative "report"

module Canary
  LANE = "candidate"

  def self.plan
    gems = JSON.parse(ENV.fetch("GEMS", "").then { |text| text.empty? ? "{}" : text })
    snapshot = snapshot(spinel: ENV.fetch("SPINEL", "edge"), upstream: ENV.fetch("UPSTREAM", ""),
                        channel: ENV.fetch("CHANNEL", "edge"), gems: gems)
    puts "Testing #{snapshot}"
    builds, checks = jobs(snapshot, [LANE])
    File.open(ENV.fetch("GITHUB_OUTPUT"), "a") do |file|
      {snapshot:, builds:, checks:}.each { |key, value| file.puts "#{key}=#{JSON.generate(value)}" }
    end
  end

  def self.report(snapshot)
    text, green = summary(snapshot, collect(snapshot, LANE, "results"))
    puts text
    File.write(ENV["GITHUB_STEP_SUMMARY"], text, mode: "a") if ENV["GITHUB_STEP_SUMMARY"]
    exit green
  end
end

if $PROGRAM_NAME == __FILE__
  case ARGV.fetch(0)
  when "plan" then Canary.plan
  when "report" then Canary.report(JSON.parse(ENV.fetch("SNAPSHOT")))
  end
end

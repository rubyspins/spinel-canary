require "json"
require "time"

module Canary
  # A completed comparison can report a regression.
  def self.recent_schedule?(runs, now)
    runs.any? do |run|
      run["event"] == "schedule" && run["status"] == "completed" &&
        %w[success failure].include?(run["conclusion"]) &&
        now - Time.iso8601(run.fetch("updated_at")) < 45 * 60
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts "recent=#{Canary.recent_schedule?(JSON.parse(STDIN.read).fetch("workflow_runs"), Time.now)}"
end

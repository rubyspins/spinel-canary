require_relative "revisions"

module Canary
  def self.jobs(snapshot, lanes, platforms = OS)
    builds = lanes.product(platforms).map { |lane, os| { "lane" => lane, "os" => os } }
    checks = builds.product(snapshot.fetch("gems").keys).map do |build, project|
      build.merge("project" => project, "ruby" => GEMS.fetch(project).fetch("ruby", "4.0"))
    end
    [builds, checks]
  end
end

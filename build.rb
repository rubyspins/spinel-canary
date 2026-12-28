require_relative "revisions"
require "fileutils"

module Canary
  # What to fetch: the commit to test and, when a candidate names one, the matz commit to merge in.
  def self.sources(snapshot, lane)
    upstream = snapshot["upstream"] if lane == "candidate"
    list = [[snapshot.fetch("repository", "rubyspins/spinel"), snapshot.fetch("fork")]]
    list << ["matz/spinel", upstream] if upstream
    raise "invalid SHA" unless list.all? { |_, sha| SHA.match?(sha) }

    list
  end

  def self.prepare(snapshot, lane)
    list = sources(snapshot, lane)
    fork, upstream = list.map(&:last)
    capture("git", "init", "-q", "compiler")
    Dir.chdir("compiler") do
      list.each do |repository, sha|
        capture("git", "fetch", "--no-tags", "--filter=blob:none", "https://github.com/#{repository}.git", sha)
      end
      sha = merge(fork, upstream)
      capture("git", "checkout", "--quiet", "--detach", sha)
      sha
    end
  end

  def self.verify(root, sha)
    raise "unexpected checkout" unless SHA.match?(sha) && capture("git", "-C", root, "rev-parse", "HEAD") == sha

    version = capture(File.join(root, "bin/spinel"), "--version")
    raise "unexpected compiler: #{version}" unless version.include?(sha[0, 8])

    puts version
  end

  def self.build(snapshot, lane)
    result = { "status" => "infrastructure", "command" => "prepare compiler" }
    begin
      sha = result["sha"] = prepare(snapshot, lane)
      # Keep a shallow repository so downstream revision checks work after extraction.
      capture("git", "clone", "--depth=1", "--no-local", "compiler", "spinel")
      capture("git", "-C", "spinel", "remote", "remove", "origin")
      %w[deps -j4].each do |arg|
        result["command"] = "make #{arg}"
        unless system("make", "-C", "spinel", arg)
          result["status"] = "build" if arg == "-j4"
          return
        end
      end
      verify("spinel", sha)
      capture("tar", "-czf", "compiler.tgz", "spinel")
      result["status"] = "pass"
    rescue Conflict => e
      result.update("status" => "conflict", "error" => e.message)
    rescue StandardError => e
      result["error"] = e.message
    ensure
      File.write("build.json", JSON.generate(result))
    end
  end
end

Canary.build(JSON.parse(ENV.fetch("SNAPSHOT")), ENV.fetch("LANE")) if $PROGRAM_NAME == __FILE__

require_relative "revisions"
require "fileutils"

module Canary
  def self.prepare(snapshot, lane)
    fork = snapshot.fetch("fork")
    upstream = snapshot.fetch("upstream") if lane == "candidate"
    raise "invalid SHA" unless [fork, upstream].compact.all? { |v| SHA.match?(v) }
    capture("git", "init", "-q", "compiler")
    Dir.chdir("compiler") do
      [["rubyspins", fork], ["matz", upstream]].each do |owner, sha|
        next unless sha
        capture("git", "remote", "add", owner, "https://github.com/#{owner}/spinel.git")
        capture("git", "fetch", "--no-tags", "--filter=blob:none", owner, sha)
      end
      sha = merge(fork, upstream)
      capture("git", "checkout", "--quiet", "--detach", sha)
      sha
    end
  end

  def self.verify(root, sha)
    raise "unexpected checkout" unless SHA.match?(sha) && capture("git", "-C", root, "rev-parse", "HEAD") == sha
    version = capture(File.join(root, "bin/spinel"), "--version")
    raise "unexpected compiler: #{version}" unless version.include?(sha[0,8])
    puts version
  end

  def self.build(snapshot, lane)
    result = {"status"=>"infrastructure", "command"=>"prepare compiler"}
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
      result.update("status"=>"conflict", "error"=>e.message)
    rescue StandardError => e
      result["error"] = e.message
    ensure
      File.write("build.json", JSON.generate(result))
    end
  end
end

Canary.build(JSON.parse(ENV.fetch("SNAPSHOT")), ENV.fetch("LANE")) if $PROGRAM_NAME == __FILE__

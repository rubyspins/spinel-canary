require "json"
require "digest"
require "open3"
require_relative "matrix"

module Canary
  OS = %w[ubuntu-24.04 ubuntu-24.04-arm]
  HISTORY = {
    "spinoff"=>"38e8d6783ab37c544b110a388ae5197410fbb639",
    "spin-jobs"=>"d9958683494ed935953b0976177b74f791e14fac",
    "spin-road"=>"53d603ce451c664ccfcb0a541dbc1ff4f6f33de5"
  }
  def self.capture(*cmd)
    out, status = Open3.capture2(*cmd)
    raise "#{cmd.first} failed" unless status.success?
    out.strip
  end

  def self.revision(repo, ref = "HEAD")
    raise "invalid revision" unless /\A(?:HEAD|[a-f0-9]{7,40})\z/.match?(ref)
    sha = capture("gh", "api", "repos/#{repo}/commits/#{ref}", "--jq", ".sha")
    raise "invalid commit" unless SHA.match?(sha)
    sha
  end

  def self.snapshot(fork: "", upstream: "", replay: false)
    f = revision("rubyspins/spinel", fork.empty? ? "HEAD" : fork)
    u = revision("matz/spinel", upstream.empty? ? "HEAD" : upstream) unless replay
    gems = replay ? HISTORY : GEMS.keys.to_h { |n| [n, revision("rubyspins/#{n}")] }
    {"fork"=>f, "upstream"=>u, "gems"=>gems, "config"=>ENV.fetch("GITHUB_SHA"), "replay"=>replay}
  end

  def self.key(snapshot, lane)
    data = snapshot.dup
    data.delete("upstream") if lane == "baseline"
    Digest::SHA256.hexdigest(JSON.generate(data.sort))
  end

  def self.pending(snapshot, state)
    lanes = snapshot["replay"] ? ["baseline"] : %w[baseline candidate]
    lanes.reject do |lane|
      record = state[lane] || {}
      !snapshot["replay"] && record["key"] == key(snapshot, lane) && record["complete"]
    end
  end

  # Identical commit IDs on both build hosts and in the publisher.
  def self.merge(fork, upstream)
    return fork unless upstream && !system("git", "merge-base", "--is-ancestor", upstream, fork)
    output, status = Open3.capture2("git", "merge-tree", "--write-tree", fork, upstream)
    if status.exitstatus == 1
      raise Conflict, output.lines.grep(/^CONFLICT/).join
    end
    raise "merge-tree failed" unless status.success?
    tree = output.lines.first.strip
    date = capture("git", "show", "-s", "--format=%cI", upstream)
    env = {}
    %w[AUTHOR COMMITTER].each do |role|
      env["GIT_#{role}_DATE"] = date
      env["GIT_#{role}_NAME"] = "RubySpins"
      env["GIT_#{role}_EMAIL"] = "github-actions[bot]@users.noreply.github.com"
    end
    capture(env, "git", "commit-tree", tree, "-p", fork, "-p", upstream,
            "-m", "Merge matz/spinel through #{upstream[0,10]}")
  end
  class Conflict < StandardError; end
end

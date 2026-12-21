require_relative "jobs"

module Canary
  def self.clean(message)
    message.to_s.scrub.gsub(/\e\[[\d;]*m/, "").gsub(%r{\w+://\S+@}, "[redacted]@")
      .gsub(/(?:gh[pousr]_|github_pat_)\w+|(?:token|secret|password|key)\s*[:=]\s*\S+/i, "[redacted]")
      .gsub(/[@`<>]/, "_").gsub(%r{/(?:Users|home)/[^/\s]+}, "~")[0,1500]
  end

  def self.signature(project, command, message)
    stable = clean(message).lines.first.to_s.gsub(/\b[0-9a-f]{7,40}\b|\d+|\/tmp\/[^\s:]+/, "*")
    Digest::SHA256.hexdigest([project, command, stable].join("\n"))[0,20]
  end

  def self.read_result(path, fallback)
    JSON.parse(File.read(path, 200_000))
  rescue Errno::ENOENT, JSON::ParserError
    fallback
  end

  def self.collect(snapshot, lane, root)
    rows = {}
    builds, checks = jobs(snapshot, [lane])
    builds.each do |build|
      os = build["os"]
      dir = "#{root}/live-build-#{lane}-#{os}"
      result = read_result("#{dir}/build.json", {})
      status = result["status"]
      status = "infrastructure" unless %w[pass build conflict].include?(status)
      status = "infrastructure" if status == "pass" && !SHA.match?(result["sha"].to_s)
      error = result["error"]
      if status == "build" && File.exist?("#{dir}/compiler.log")
        error = File.foreach("#{dir}/compiler.log").grep(/error:|Error /).first(4).join
      end
      rows[[os,"spinel","build"]] = [status, error, result["sha"]]
      next unless status == "pass"
      checks.select { |c| c["os"] == os }.each do |check|
        repo = check["project"]
        data = read_result("#{root}/live-check-#{lane}-#{os}-#{repo}/checks.json", [])
        commands = GEMS.fetch(repo).fetch("checks")
        setup = data.find { |r| r["status"] == "infrastructure" }
        complete = commands.all? { |cmd| data.any? { |r| r["command"] == cmd && %w[pass failure].include?(r["status"]) } }
        rows[[os,repo,"setup"]] = [complete ? "pass" : "infrastructure", setup&.fetch("error",nil), result["sha"]]
        commands.each do |cmd|
          row = data.find { |r| r["command"] == cmd }
          next unless row && %w[pass failure].include?(row["status"])
          rows[[os,repo,cmd]] = [row["status"], row["error"], result["sha"]]
        end
      end
    end
    rows
  end

  def self.reduce(state, snapshot, lane, rows)
    green = rows.values.all? { |status,| status == "pass" }
    complete = rows.values.none? { |status,| status == "infrastructure" }
    builds = OS.map { |os| rows.fetch([os,"spinel","build"]) }
    if builds.all? { |status,| status == "pass" }
      raise "architecture mismatch" unless builds.map(&:last).uniq.one?
      raise "wrong baseline" if lane == "baseline" && builds.first.last != snapshot["fork"]
    end
    record = state[lane] ||= {}
    passing = record["passing"] ||= {}
    failures = record["failures"] ||= {}
    rows.each do |(os,repo,cmd),(status,error,sha)|
      id = [os,repo,cmd].join("|")
      if status == "pass"
        passing[id] = sha
        failures.delete(id)
        next
      end
      kind = case status
             when "infrastructure" then "Infrastructure failure"
             when "conflict" then "Merge conflict"
             when "build" then "Compiler build failure"
             else
               baseline = state.dig("baseline","passing",id)
               native = cmd != "bin/test cruby"
               passed = baseline == snapshot["fork"] && !state.dig("baseline","failures",id)
               native && lane == "candidate" && passed ? "Compiler regression" : "Downstream failure"
             end
      message = clean(error.to_s.empty? ? "Missing result or interrupted job. See Actions log." : error)
      key = signature(repo,cmd,message)
      first = failures[id]&.dig("key") == key && failures[id]["first"]
      failures[id] = {"key"=>key,"kind"=>kind,"first"=>first || sha || snapshot["upstream"] || snapshot["fork"],
        "last"=>passing[id], "sha"=>sha, "error"=>message, "repo"=>repo,"cmd"=>cmd,"os"=>os,
        "downstream"=>snapshot["gems"][repo],"fork"=>snapshot["fork"],"upstream"=>snapshot["upstream"],"lane"=>lane}
    end
    record.update("green"=>green, "complete"=>complete, "key"=>key(snapshot,lane), "sha"=>builds.first.last)
  end

  def self.issues(state, url, api)
    tracked = state["issues"] ||= {}
    current = %w[baseline candidate].flat_map { |l| (state.dig(l,"failures") || {}).values }.group_by { |f| f["key"] }
    current.each do |key, group|
      row = group.first
      title = "#{row['kind']} in #{row['repo']} · #{row['cmd']} [#{key}]"
      body = group.map do |f|
        <<~MD
          **#{f["lane"]} · #{f["os"]}**
          First failing `#{f["first"]}`, last passing `#{f["last"] || "unknown"}`.
          Compiler `#{f["sha"] || "unbuilt"}`, downstream `#{f["downstream"] || "n/a"}`.
          [Compare](https://github.com/rubyspins/spinel/compare/#{f["fork"]}...matz:#{f["upstream"]})
          ```
          ruby local.rb #{f["fork"]} #{f["upstream"]} #{f["lane"]} #{f["repo"]} #{f["downstream"]}
          #{f["cmd"]}
          #{f["error"]}
          ```
        MD
      end.join("\n")
      digest = Digest::SHA256.hexdigest(body)
      next if tracked.dig(key,"digest") == digest
      number = api.call(tracked.dig(key,"number"), title, body+"\n[Logs and artifacts](#{url})", "open")
      tracked[key] = {"number"=>number,"digest"=>digest}
    end
    (tracked.keys - current.keys).each do |key|
      api.call(tracked.fetch(key).fetch("number"), nil, "Recovered in [this run](#{url}).", "closed")
      tracked.delete(key)
    end
  end
end

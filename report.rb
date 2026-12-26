require_relative "jobs"

module Canary
  def self.clean(message)
    message.to_s.scrub.gsub(/\e\[[\d;]*m/, "").gsub(%r{\w+://\S+@}, "[redacted]@")
      .gsub(/(?:gh[pousr]_|github_pat_)\w+|(?:token|secret|password|key)\s*[:=]\s*\S+/i, "[redacted]")
      .gsub(/[@`<>]/, "_").gsub(%r{/(?:Users|home)/[^/\s]+}, "~")[0,1500]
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

  # A Markdown table of what did not pass, and whether every project that counts did.
  def self.summary(snapshot, rows)
    bad = rows.reject { |_, (status, _)| status == "pass" }
    green = bad.none? { |(_, repo, _),| repo == "spinel" || GEMS.fetch(repo)["channel"] != "app" }
    source = "#{snapshot.fetch("repository", "rubyspins/spinel")} #{snapshot["fork"][0,10]}"
    source += " with matz/spinel #{snapshot["upstream"][0,10]}" if snapshot["upstream"]
    text = +"## #{green ? "Passed" : "Failed"}: #{source}\n\n#{rows.size - bad.size} of #{rows.size} checks passed.\n"
    unless bad.empty?
      text << "\n| Project | Check | System | Result | First error |\n| --- | --- | --- | --- | --- |\n"
      bad.each do |(os, repo, cmd), (status, error)|
        line = clean(error).lines.map(&:strip).reject(&:empty?).first.to_s.gsub("|", "&#124;")
        text << "| #{repo} | #{cmd.gsub("|", "&#124;")} | #{os} | #{status} | #{line} |\n"
      end
    end
    [text, green]
  end
end

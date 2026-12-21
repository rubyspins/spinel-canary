require_relative "report"
require_relative "promote"

module Canary
  REPO = "rubyspins/spinel-canary"
  def self.api(path, method="GET", **payload)
    args = ["gh","api","repos/#{REPO}/#{path}","-X",method]
    args += ["--input","-"] unless payload.empty?
    out, status = Open3.capture2({"GH_TOKEN"=>ENV["STATE_TOKEN"] || ENV["GH_TOKEN"]}, *args, stdin_data: JSON.generate(payload))
    raise "GitHub API failed for #{path}" unless status.success?
    JSON.parse(out)
  end

  def self.load_state
    return {} unless api("branches?per_page=100").any? { |b| b["name"] == "canary-state" }
    file = api("contents/results.json?ref=canary-state")
    JSON.parse(Base64.decode64(file.fetch("content"))).merge("blob"=>file.fetch("sha"))
  end

  def self.save_state(state)
    blob = state.delete("blob")
    fields = {branch:"canary-state", message:"Record compatibility run", content:Base64.strict_encode64(JSON.generate(state))}
    if blob
      fields[:sha] = blob
    else
      tree = api("git/trees","POST",tree:[{path:"results.json",mode:"100644",type:"blob",content:JSON.generate(state)}])
      commit = api("git/commits","POST",message:"Start compatibility record",tree:tree.fetch("sha"),parents:[])
      return api("git/refs","POST",ref:"refs/heads/canary-state",sha:commit.fetch("sha"))
    end
    api("contents/results.json","PUT",**fields)
  end

  def self.update_issue(number, title, body, status)
    if status == "closed"
      api("issues/#{number}/comments","POST",body:body)
      api("issues/#{number}","PATCH",state:"closed")
    else
      if number.nil?
        marker = title[/\[[a-f0-9]+\]\z/]
        existing = api("issues?state=open&per_page=100").find do |i|
          i.dig("user","login") == "github-actions[bot]" && i["title"].end_with?(marker)
        end
        number = existing&.fetch("number")
      end
      api(number ? "issues/#{number}" : "issues",number ? "PATCH" : "POST",title:title,body:body).fetch("number")
    end
  end

  def self.output(values)
    File.open(ENV.fetch("GITHUB_OUTPUT"),"a") do |f|
      values.each { |key,value| f.puts "#{key}=#{JSON.generate(value)}" }
    end
  end

  def self.plan
    fork = ENV.fetch("FORK","")
    upstream = ENV.fetch("UPSTREAM","")
    manual = !fork.empty? || !upstream.empty?
    snapshot = snapshot(fork:fork, upstream:upstream, replay:manual && upstream.empty?)
    state = manual ? {} : load_state
    lanes = pending(snapshot,state)
    builds, checks = jobs(snapshot,lanes)
    promote = proposals(state,snapshot,Time.now.to_i,force:ENV["FORCE"]=="true")
    puts "Revisions #{snapshot}, testing #{lanes}"
    output(snapshot:snapshot, builds:builds, checks:checks, lanes:lanes, manual:manual,
           work:!lanes.empty?, report:!lanes.empty? || (!promote.empty? && ENV["APP"] == "true"))
  end

  def self.report(s, lanes)
    state = ENV["MANUAL"] == "true" ? {} : load_state
    now = Time.now.to_i
    state["started"] ||= now
    url = "https://github.com/#{REPO}/actions/runs/#{ENV.fetch('GITHUB_RUN_ID')}"
    lanes.each do |lane|
      record = reduce(state,s,lane,collect(s,lane,"results"))
      puts "#{lane}: #{record.except('passing','failures')}"
      if lane == "candidate" && record["green"] && state.dig("baseline","green")
        state["successful"] = (state.fetch("successful",[]) + [record["key"]]).uniq.last(2)
      end
    end
    if ENV["MANUAL"] == "true"
      lanes.each { |l| puts state[l]["failures"].to_json }
      abort "Manual replay failed" unless lanes.all? { |l| state[l]["green"] }
      return
    end
    issues(state,url,method(:update_issue))
    state["validated"] = api("actions/workflows/replay.yml/runs?branch=main&status=success&per_page=1")["total_count"].positive?
    save_state(state)
    repos = proposals(state,s,now,force:ENV["FORCE"]=="true")
    output(repos:repos, publish:!repos.empty?)
    abort "See compatibility issues" unless lanes.all? { |l| state[l]["green"] }
  end

  def self.publish(s, repos)
    state = load_state
    raise "stale inputs" unless snapshot == s
    expected = proposals(state,s,Time.now.to_i,force:ENV["FORCE"]=="true")
    raise "stale proposals" unless repos == expected
    url = "https://github.com/#{REPO}/actions/runs/#{ENV.fetch('GITHUB_RUN_ID')}"
    repos.each { |repo| promote(repo,s,state,url) }
    state["proposed"] = state.dig("candidate","sha") if repos.include?("spinel")
    state["repinned"] = Time.now.to_i if (repos - ["spinel"]).any?
    save_state(state)
  end
end

if $PROGRAM_NAME == __FILE__
  case ARGV.fetch(0)
  when "plan" then Canary.plan
  when "report" then Canary.report(JSON.parse(ENV.fetch("SNAPSHOT")),JSON.parse(ENV.fetch("LANES")))
  when "publish" then Canary.publish(JSON.parse(ENV.fetch("SNAPSHOT")),JSON.parse(ENV.fetch("REPOS")))
  end
end

require_relative "build"
require "base64"
require "tmpdir"
require "time"

module Canary
  def self.eligible?(state, snapshot, now)
    !snapshot["replay"] && state.fetch("started", now) <= now - 48*3600 &&
      state.fetch("successful", []).uniq.size >= 2 && state["validated"] &&
      pending(snapshot,state).empty?
  end

  def self.proposals(state, snapshot, now, force: false)
    return [] unless eligible?(state,snapshot,now)
    list = []
    if state.dig("candidate","green") && state.dig("candidate","sha") != snapshot["fork"] &&
       state["proposed"] != state.dig("candidate","sha")
      list << "spinel"
    end
    if state.dig("baseline","green") && state.dig("baseline","sha") == snapshot["fork"] &&
       (force || state.fetch("repinned",0) <= now - 86_400)
      list.concat(GEMS.select { |_,row| row["pin"] }.keys)
    end
    list
  end

  def self.save_pr(target, base, branch, title, url)
    number = capture("gh","pr","list","-R",target,"--base",base,"--head",branch,"--json","number","--jq",".[0].number // empty")
    args = number.empty? ? ["create","--base",base,"--head",branch] : ["edit",number]
    capture("gh","pr",*args,"-R",target,"--title",title,"--body","Verified in [the downstream matrix](#{url}). Review and merge manually.")
  end

  def self.rolling(repo, branch, base, sha, title, url)
    target = "rubyspins/#{repo}"
    remote = "https://github.com/#{target}.git"
    old = capture("git","ls-remote",remote,"refs/heads/#{branch}").split.first
    if old && old != sha
      author = capture("gh","api","repos/#{target}/commits/#{old}","--jq",".commit.author.email")
      raise "unexpected branch owner" unless author == "github-actions[bot]@users.noreply.github.com"
    end
    if old != sha
      auth = Base64.strict_encode64("x-access-token:#{ENV.fetch('GH_TOKEN')}")
      env = {"GIT_CONFIG_COUNT"=>"1","GIT_CONFIG_KEY_0"=>"http.https://github.com/.extraheader",
             "GIT_CONFIG_VALUE_0"=>"AUTHORIZATION: basic #{auth}"}
      capture(env, "git", "push", "--force-with-lease=refs/heads/#{branch}:#{old}", remote, "#{sha}:refs/heads/#{branch}")
    end
    save_pr(target, base, branch, title, url)
  end

  def self.promote(repo, snapshot, state, url)
    Dir.mktmpdir do |dir|
      Dir.chdir(dir) do
        if repo == "spinel"
          sha = prepare(snapshot,"candidate")
          raise "merge changed" unless sha == state.dig("candidate","sha")
          Dir.chdir("compiler") do
            raise "stale fork" unless revision("rubyspins/spinel") == snapshot["fork"]
            rolling(repo,"canary/upstream","master",sha,"Merge matz/spinel through #{snapshot['upstream'][0,10]}",url)
          end
        else
          target = "rubyspins/#{repo}"
          capture("git","clone","-q","--depth=1","https://github.com/#{target}.git",repo)
          Dir.chdir(repo) do
            raise "stale downstream" unless capture("git","rev-parse","HEAD") == snapshot.fetch("gems").fetch(repo)
            base = capture("git","branch","--show-current")
            paths = repin(repo,".",snapshot.fetch("fork"))
            next if system("git","diff","--quiet","--",*paths)
            title = "Pin Spinel to #{snapshot['fork'][0,10]}"
            capture("git","-c","user.name=RubySpins","-c","user.email=github-actions[bot]@users.noreply.github.com",
                    "commit","-qm",title,"--",*paths)
            rolling(repo,"canary/spinel",base,capture("git","rev-parse","HEAD"),title,url)
          end
        end
      end
    end
  end
end

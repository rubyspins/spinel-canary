require_relative "check"

fork, upstream, lane, repo, sha = ARGV
abort "Usage: ruby local.rb FORK_SHA UPSTREAM_SHA baseline|candidate PROJECT [PROJECT_SHA]" unless
  [fork,upstream].all? { |v| Canary::SHA.match?(v.to_s) } && %w[baseline candidate].include?(lane) &&
  (repo == "spinel" || (Canary::GEMS.key?(repo) && Canary::SHA.match?(sha.to_s)))
unless ENV["IN_CANARY"]
  version = Canary::GEMS.fetch(repo,{}).fetch("ruby","4.0")
  system("podman","build","--build-arg","RUBY_VERSION=#{version}","-t","localhost/spinel-repro:#{version}",__dir__,exception:true)
  exec("podman","run","--rm","localhost/spinel-repro:#{version}",*ARGV)
end

snapshot = {"fork"=>fork, "upstream"=>upstream, "gems"=>{repo=>sha}}
Canary.build(snapshot,lane)
build = JSON.parse(File.read("build.json"))
abort build.inspect unless build["status"] == "pass"
exit if repo == "spinel"
ENV.update("PROJECT"=>repo, "SPINOFF_PG_URL"=>"postgres://spinoff:spinoff@127.0.0.1:5432/spinoff_test")
system("bash","setup.sh",exception:true)
Canary.exercise(repo,snapshot,build.fetch("sha"))
puts File.read("checks.json")
exit JSON.parse(File.read("checks.json")).all? { |r| r["status"] == "pass" }

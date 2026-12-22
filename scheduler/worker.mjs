const workflows = new Map([
  ["17 */2 * * *", "hourly.yml"],
  ["47 * * * *", "watch.yml"],
]);

export default {
  async scheduled({ cron }, env) {
    const workflow = workflows.get(cron);
    if (!workflow || !env.DISPATCH_TOKEN) throw new Error("Missing timer configuration");
    const body = { ref: "main" };
    if (workflow === "hourly.yml") body.inputs = { timer: true };
    const url = "https://api.github.com/repos/rubyspins/spinel-canary/actions/workflows/";
    const response = await fetch(url + workflow + "/dispatches", {
      method: "POST",
      redirect: "manual",
      headers: {
        Authorization: "Bearer " + env.DISPATCH_TOKEN,
        "User-Agent": "spinel-canary-timer",
        "Content-Type": "application/json",
        Accept: "application/vnd.github+json",
      },
      body: JSON.stringify(body),
    });
    if (!response.ok) throw new Error(workflow + " dispatch failed with HTTP " + response.status);
  },
};

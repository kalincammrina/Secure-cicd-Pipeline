const { createApp } = require("./app");

const port = Number(process.env.PORT) || 3000;
const server = createApp().listen(port, () => console.log(`listening on :${port}`));

// Kubernetes sends SIGTERM before stopping a pod: finish requests, then exit.
process.on("SIGTERM", () => server.close(() => process.exit(0)));

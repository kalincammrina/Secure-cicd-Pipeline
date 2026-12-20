const { test } = require("node:test");
const assert = require("node:assert/strict");
const request = require("supertest");
const { createApp } = require("../src/app");

test("health check", async () => {
  const res = await request(createApp()).get("/healthz");
  assert.equal(res.status, 200);
  assert.deepEqual(res.body, { status: "ok" });
});

test("security headers are set and framework is hidden", async () => {
  const res = await request(createApp()).get("/healthz");
  assert.ok(res.headers["content-security-policy"]);
  assert.equal(res.headers["x-content-type-options"], "nosniff");
  assert.equal(res.headers["x-powered-by"], undefined);
});

test("create, list, update and delete a task", async () => {
  const app = createApp();
  const created = await request(app).post("/api/tasks").send({ title: "Write README" });
  assert.equal(created.status, 201);
  const { id } = created.body;

  const list = await request(app).get("/api/tasks");
  assert.equal(list.body.length, 1);

  const done = await request(app).patch(`/api/tasks/${id}`).send({ done: true });
  assert.equal(done.body.done, true);

  assert.equal((await request(app).delete(`/api/tasks/${id}`)).status, 204);
  assert.equal((await request(app).delete(`/api/tasks/${id}`)).status, 404);
});

test("input validation rejects bad data", async () => {
  const app = createApp();
  assert.equal((await request(app).post("/api/tasks").send({})).status, 400);
  assert.equal((await request(app).post("/api/tasks").send({ title: "x".repeat(201) })).status, 400);
  assert.equal((await request(app).post("/api/tasks").send({ title: { $ne: 1 } })).status, 400);
});

test("oversized bodies are rejected", async () => {
  const res = await request(createApp())
    .post("/api/tasks")
    .set("Content-Type", "application/json")
    .send(JSON.stringify({ title: "a".repeat(20000) }));
  assert.equal(res.status, 413);
});

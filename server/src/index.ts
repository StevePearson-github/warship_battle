import { createRelay } from "./relay.js";

const port = Number(process.env.PORT ?? 8787);
const host = process.env.HOST ?? "0.0.0.0";

const relay = await createRelay({
  port,
  host,
  log: (...a) => console.log(new Date().toISOString(), ...a),
});
console.log(`Warship Battle relay listening on ws://${host}:${relay.port()}  (health: /health)`);

const shutdown = async () => {
  console.log("shutting down");
  await relay.close();
  process.exit(0);
};
process.on("SIGINT", shutdown);
process.on("SIGTERM", shutdown);

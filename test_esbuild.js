const esbuild = require("./node_modules/esbuild");
esbuild.transform(require("fs").readFileSync("/tmp/test_chunk.tsx", "utf8"), { loader: "tsx", target: "esnext" })
  .then(() => process.exit(0))
  .catch(e => { process.stderr.write(e.errors[0]?.text + ' line ' + e.errors[0]?.location?.line + '\n'); process.exit(1); });

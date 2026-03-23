#!/usr/bin/env node
/* eslint-disable no-undef */

const fs = require("fs");
const { execSync } = require("child_process");

// Auto-install dependencies if missing
try {
  require.resolve("@aws-sdk/client-ssm");
} catch {
  execSync("npm install", { cwd: __dirname, stdio: "pipe" });
}

const { SSMClient, GetParameterCommand } = require("@aws-sdk/client-ssm");

async function main() {
  try {
    // Read query parameters from stdin (Terraform external data source)
    const input = JSON.parse(fs.readFileSync(0, "utf-8"));
    const { public_key_param, private_key_param } = input;

    const ssm = new SSMClient({});

    // Try to get existing keys from SSM
    try {
      const [pubResult, privResult] = await Promise.all([
        ssm.send(
          new GetParameterCommand({
            Name: public_key_param,
            WithDecryption: true,
          })
        ),
        ssm.send(
          new GetParameterCommand({
            Name: private_key_param,
            WithDecryption: true,
          })
        ),
      ]);

      // Keys exist in SSM - return them
      console.log(
        JSON.stringify({
          public_key: pubResult.Parameter.Value,
          private_key: privResult.Parameter.Value,
        })
      );
      return;
    } catch (ssmError) {
      // If parameters don't exist, generate new keys
      if (ssmError.name !== "ParameterNotFound") {
        // Re-throw unexpected errors
        throw ssmError;
      }
    }

    // Generate new VAPID keys
    const webpush = require("web-push");
    const vapidKeys = webpush.generateVAPIDKeys();

    console.log(
      JSON.stringify({
        public_key: vapidKeys.publicKey,
        private_key: vapidKeys.privateKey,
      })
    );
  } catch (error) {
    if (error.code === "MODULE_NOT_FOUND") {
      console.error(
        JSON.stringify({
          error: "Required module not found. Run: npm install",
        })
      );
    } else {
      console.error(
        JSON.stringify({
          error: error.message,
        })
      );
    }
    process.exit(1);
  }
}

main();

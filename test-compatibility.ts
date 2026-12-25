#!/usr/bin/env deno run --allow-read

/**
 * Compatibility test script for couchdb-setup.ts
 * Tests parsing logic against the local couchdb-init.sh script
 */

import { exit } from "node:process";
import { parseScript, type Setting } from "./couchdb-setup.ts";

const SCRIPT_FILE = "./couchdb-init.sh";

interface TestResult {
  success: boolean;
  message: string;
  details?: unknown;
}

/**
 * Test that the parser extracts settings from the local script
 */
function testRegexCompatibility(
  settings: Setting[],
  scriptContent: string
): TestResult {
  if (settings.length === 0) {
    return {
      success: false,
      message: "No settings parsed from local script - regex pattern may be outdated",
      details: { scriptPreview: scriptContent.slice(0, 500) },
    };
  }

  return {
    success: true,
    message: `Successfully parsed ${settings.length} settings from ${SCRIPT_FILE}`,
    details: { settings },
  };
}

/**
 * Test specific expected configuration settings
 */
function testExpectedSettings(settings: Setting[]): TestResult {
  const expectedKeys = [
    "chttpd/require_valid_user_except_for_up",
    "chttpd/max_http_request_size",
    "couchdb/max_document_size",
  ];

  const foundKeys = settings.map((s) => `${s.section}/${s.key}`);
  const missingKeys = expectedKeys.filter((key) => !foundKeys.includes(key));

  if (missingKeys.length > 0) {
    return {
      success: false,
      message: `Missing expected configuration keys: ${missingKeys.join(", ")}`,
      details: { found: foundKeys, expected: expectedKeys },
    };
  }

  return {
    success: true,
    message: "All expected configuration settings found",
    details: { foundSettings: settings.length },
  };
}

/**
 * Test for breaking changes in local script format
 */
function testScriptFormat(scriptContent: string): TestResult {
  const hasConfigEndpoint = scriptContent.includes("/_config/");
  const hasCurlCommands = scriptContent.includes("curl");
  const hasPutConfig = scriptContent.includes("_put_config");

  const issues: string[] = [];

  if (!hasConfigEndpoint) issues.push("Missing _config endpoint references");
  if (!hasCurlCommands) issues.push("Missing curl commands");
  if (!hasPutConfig) issues.push("Missing _put_config helper calls");

  if (issues.length > 0) {
    return {
      success: false,
      message: `Script format issues detected: ${issues.join(", ")}`,
      details: { issues },
    };
  }

  return {
    success: true,
    message: "Script format appears compatible",
  };
}

/**
 * Generate detailed compatibility report
 */
async function generateReport(): Promise<boolean> {
  console.log("🔍 CouchDB Setup Compatibility Test");
  console.log("=".repeat(50));

  let scriptContent: string;
  let settings: Setting[];

  try {
    scriptContent = await Deno.readTextFile(SCRIPT_FILE);
    settings = parseScript(SCRIPT_FILE);
  } catch (error) {
    console.log(
      `💥 ERROR: Failed to read/parse ${SCRIPT_FILE}: ${
        error instanceof Error ? error.message : String(error)
      }`
    );
    return false;
  }

  const tests = [
    {
      name: "Regex Pattern Compatibility",
      test: () => testRegexCompatibility(settings, scriptContent),
    },
    {
      name: "Expected Settings Validation",
      test: () => testExpectedSettings(settings),
    },
    {
      name: "Script Format Check",
      test: () => testScriptFormat(scriptContent),
    },
  ];

  let allPassed = true;

  for (const { name, test } of tests) {
    console.log(`\n📋 ${name}`);
    console.log("-".repeat(30));

    try {
      const result = test();

      if (result.success) {
        console.log(`✅ PASS: ${result.message}`);
        if (result.details) {
          console.log(`   Details: ${JSON.stringify(result.details, null, 2)}`);
        }
      } else {
        console.log(`❌ FAIL: ${result.message}`);
        if (result.details) {
          console.log(`   Details: ${JSON.stringify(result.details, null, 2)}`);
        }
        allPassed = false;
      }
    } catch (error) {
      console.log(
        `💥 ERROR: ${error instanceof Error ? error.message : String(error)}`
      );
      allPassed = false;
    }
  }

  console.log("\n" + "=".repeat(50));
  console.log(
    `🎯 Overall Result: ${allPassed ? "✅ COMPATIBLE" : "❌ INCOMPATIBLE"}`
  );

  if (!allPassed) {
    console.log("\n⚠️  Action Required:");
    console.log(`   - Review ${SCRIPT_FILE} for format changes`);
    console.log("   - Update regex patterns in couchdb-setup.ts if needed");
    console.log("   - Test with actual CouchDB configuration");
    return false;
  }
  return true;
}

// Main execution
if (import.meta.main) {
  console.log("🚀 Starting compatibility test...\n");

  const isSuccess = await generateReport();
  exit(Number(!isSuccess));
}

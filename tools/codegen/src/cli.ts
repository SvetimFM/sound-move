import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { emitSwift } from "./emit-swift";
import { emitTypeScript } from "./emit-ts";
import { emitTypeScriptValidators } from "./emit-ts-validators";
import { CodegenValidationError } from "./errors";
import { collectFixtureCopies } from "./fixtures";
import { writeGeneratedFiles } from "./io";
import { parseSchemas } from "./parser";

function repoRoot(): string {
  const here = dirname(fileURLToPath(import.meta.url));
  return join(here, "..", "..", "..");
}

export function runCodegen(root: string): { typeCount: number } {
  const schemasRoot = join(root, "schemas");
  const ir = parseSchemas(schemasRoot);

  writeGeneratedFiles(join(root, "packages/contracts/src/generated"), [
    ...emitTypeScript(ir),
    emitTypeScriptValidators(ir),
  ]);

  writeGeneratedFiles(
    join(root, "ios/Packages/HomerContracts/Sources/HomerContracts/Generated"),
    emitSwift(ir),
  );

  writeGeneratedFiles(
    join(root, "ios/Packages/HomerContracts/Tests/HomerContractsTests/Fixtures"),
    collectFixtureCopies(join(schemasRoot, "fixtures")),
  );

  return { typeCount: ir.types.size };
}

/**
 * Generates Swift for the codegen's own test-only schema set (tools/codegen/test/fixtures/, the
 * same set tools/codegen/test/*.test.ts parse and snapshot in Vitest) into CodegenCoverage, a
 * separate, non-product target of the HomerContracts package - see ios/Packages/HomerContracts/
 * Package.swift. That target's Swift test target decodes and round-trips this set's fixtures the
 * same way HomerContractsTests does for the real schemas, so every emitter feature (maps, nested
 * nullable refs, unions, enums) compiles and runs under `swift test`, not just Vitest snapshots.
 *
 * The generated Swift here needs `CalendarDate`/`JSONValue` from HomerContracts, which is a
 * different Swift module from CodegenCoverage, so (unlike runCodegen's emitSwift(ir) call) this
 * passes "HomerContracts" as emitSwift's extraImport.
 */
export function runCodegenCoverage(root: string): { typeCount: number } {
  const coverageSchemasRoot = join(root, "tools/codegen/test/fixtures");
  const ir = parseSchemas(coverageSchemasRoot);

  writeGeneratedFiles(
    join(root, "ios/Packages/HomerContracts/Sources/CodegenCoverage/Generated"),
    emitSwift(ir, "HomerContracts"),
  );

  writeGeneratedFiles(
    join(root, "ios/Packages/HomerContracts/Tests/CodegenCoverageTests/Fixtures"),
    collectFixtureCopies(join(coverageSchemasRoot, "fixtures")),
  );

  return { typeCount: ir.types.size };
}

function main(): void {
  try {
    const root = repoRoot();
    const { typeCount } = runCodegen(root);
    const { typeCount: coverageTypeCount } = runCodegenCoverage(root);
    console.log(
      `codegen: wrote ${typeCount} types (TypeScript + Swift) and synced fixtures; ` +
        `${coverageTypeCount} coverage type(s) synced to CodegenCoverage.`,
    );
  } catch (error) {
    if (error instanceof CodegenValidationError) {
      console.error(error.message);
      process.exitCode = 1;
      return;
    }
    throw error;
  }
}

main();

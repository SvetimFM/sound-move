/** One subset violation: which file, where in it (an RFC 6901 JSON pointer), and why. */
export interface SchemaError {
  file: string;
  pointer: string;
  message: string;
}

/** Thrown once, after collecting every violation found across every schema file. */
export class CodegenValidationError extends Error {
  readonly violations: SchemaError[];

  constructor(violations: SchemaError[]) {
    super(formatViolations(violations));
    this.name = "CodegenValidationError";
    this.violations = violations;
  }
}

export function formatViolations(violations: SchemaError[]): string {
  const lines = violations.map((v) => `${v.file}${v.pointer ? `#${v.pointer}` : ""}: ${v.message}`);
  return `${violations.length} schema subset violation(s):\n${lines.join("\n")}`;
}

/** Internal control-flow signal used while parsing a single file: caught per-file by the parser. */
export class SchemaParseError extends Error {
  readonly pointer: string;

  constructor(pointer: string, message: string) {
    super(message);
    this.name = "SchemaParseError";
    this.pointer = pointer;
  }
}

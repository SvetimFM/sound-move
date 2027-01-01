/** Small, shared string-case helpers. Schemas/README.md section "Rules" is the source of truth. */

const PASCAL_CASE = /^[A-Z][A-Za-z0-9]*$/;
const CAMEL_CASE = /^[a-z][A-Za-z0-9]*$/;
const LOWER_SNAKE_CASE = /^[a-z][a-z0-9_]*$/;
const DOTTED_LOWER_SNAKE_CASE = /^[a-z][a-z0-9_]*(?:\.[a-z][a-z0-9_]*)+$/;

export function isPascalCase(value: string): boolean {
  return PASCAL_CASE.test(value);
}

export function isCamelCase(value: string): boolean {
  return CAMEL_CASE.test(value);
}

export function isLowerSnakeCase(value: string): boolean {
  return LOWER_SNAKE_CASE.test(value);
}

export function isDottedLowerSnakeCase(value: string): boolean {
  return DOTTED_LOWER_SNAKE_CASE.test(value);
}

/** "homeId" -> "HomeId". Used to name an inline enum from its parent title + property name. */
export function capitalizeFirst(value: string): string {
  return value.charAt(0).toUpperCase() + value.slice(1);
}

/** "HomeAdded" -> "homeAdded". Used for Swift union case names, derived from a member's type name. */
export function lowercaseFirst(value: string): string {
  return value.charAt(0).toLowerCase() + value.slice(1);
}

/**
 * "foo_bar" -> "fooBar". Used for Swift enum case names, derived from a lower_snake_case wire
 * value. Shared by the parser (to reject reserved values and case-name collisions at the source,
 * with a file and JSON pointer) and the Swift emitter (which applies the exact same mapping when
 * generating code), so the two can never disagree about what a value's case name is.
 */
export function swiftCaseNameFor(value: string): string {
  const parts = value.split("_").filter((p) => p.length > 0);
  return parts.map((p, i) => (i === 0 ? p : capitalizeFirst(p))).join("");
}

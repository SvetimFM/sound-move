/**
 * Renders a structured RoomPlanSummary as plain text for a prompt - shared by
 * inventory-from-capture.ts and tasks/walkthrough-step.ts (both vision tasks that take a scan as
 * a hint, never a rule - ADR-0009, "the harness equips"). Every field is numeric or a closed enum
 * (schemas/common/RoomPlanSummary.schema.json), so there is no free text here for a user, a
 * document or a photo to have smuggled something into, and so no class-E redaction to run on it.
 */
import type { RoomPlanSummary } from "@homer/contracts";

export function formatRoomPlanSummary(summary: RoomPlanSummary): string {
  const lines = [
    "On-device RoomPlan scan of this room (selected details only, approximate bounds):",
  ];
  if (summary.dimensions) {
    const { widthFt, lengthFt, wallHeightFt } = summary.dimensions;
    if (widthFt > 0 && lengthFt > 0) {
      lines.push(`- Floor section bounds: ${widthFt}ft x ${lengthFt}ft.`);
    }
    if (wallHeightFt > 0) {
      lines.push(`- Tallest recorded wall: ${wallHeightFt}ft.`);
    }
  }
  if (summary.surfaces.length > 0) {
    const counts = new Map<string, number>();
    for (const surface of summary.surfaces) {
      counts.set(surface.kind, (counts.get(surface.kind) ?? 0) + 1);
    }
    const summarized = [...counts.entries()].map(([kind, count]) => `${count} ${kind}(s)`);
    lines.push(`- Surfaces: ${summarized.join(", ")}.`);
  }
  if (summary.objects.length > 0) {
    lines.push(
      "- RoomPlan has already measured these objects (width x depth x height). Do not report them again.",
    );
    for (const object of summary.objects) {
      lines.push(
        `  - ${object.category}: ${object.widthFt}ft x ${object.lengthFt}ft x ${object.heightFt}ft (${object.confidence} confidence in object type)`,
      );
    }
  }
  lines.push(
    "Do not infer clearances, usable floor area, ceiling height or weight from these bounds.",
  );
  return lines.join("\n");
}

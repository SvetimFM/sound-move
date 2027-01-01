// GENERATED FILE - do not edit.
// Source: schemas/common/MoverProfile.schema.json

import type { MoverProfileOrigin } from "./MoverProfileOrigin";
import type { MoverProfileRole } from "./MoverProfileRole";

/** A potential provider for one move. Public business details only. No personal contacts, web links or private notes. */
export interface MoverProfile {
  /** Company name as recorded by the resident. */
  name: string;
  /** A separate trade name, if given. */
  tradeName: string | null;
  /** How this company described its role. A claim, never proof of authority. */
  role: MoverProfileRole;
  /** How this lead reached the resident. An official directory can provide a name before the service-specific check. */
  origin: MoverProfileOrigin;
  /** Washington UTC company identifier, separate from any permit. */
  utcId: string | null;
  /** Washington household goods permit as reported by the resident. */
  permit: string | null;
  /** Claimed federal USDOT number. */
  usdot: string | null;
  /** Claimed federal motor carrier number. */
  mc: string | null;
}

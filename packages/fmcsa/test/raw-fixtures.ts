/**
 * Raw, pre-mapping FMCSA QCMobile API response fixtures shared by mapping.test.ts and
 * client.test.ts. Not schema fixtures (schemas/fixtures/ is for Homer's own contract types,
 * per schemas/README.md) - these represent the *upstream* API's own JSON, which Homer does not
 * own and has not formalized as a schema.
 *
 * Field names and the overall envelope shape split into two confidence tiers - see mapping.ts's
 * module note for the full citation:
 *
 * CONFIRMED against the official FMCSA developer documentation (fetched directly on 2026-10-09
 * from https://mobile.fmcsa.dot.gov/QCDevsite/docs/qcApi and .../docs/apiElements): the carrier
 * element names used below - dotNumber, mcNumber, legalName, dbaName, allowToOperate (Y/N),
 * outOfService (Y/N), outOfServiceDate (MM/DD/YYYY) - and that every response is JSON.
 *
 * ASSUMED (not shown on those pages; taken from the best publicly documented secondary shape,
 * a long-standing open-source QCMobile client, and handled leniently in mapping.ts so a real
 * difference degrades gracefully instead of throwing): the response envelope (bare object vs
 * `{ content: [...] }`), the /authority field names (commonAuthorityStatus,
 * contractAuthorityStatus, brokerAuthorityStatus) and their status vocabulary, the
 * /cargo-carried shape (a list of `{ cargoClassDesc }` entries), and `safetyRating`.
 */

export const RAW_CARRIER_ACTIVE = {
  dotNumber: 44110,
  mcNumber: "1515",
  legalName: "GREYHOUND LINES INC",
  dbaName: null,
  allowToOperate: "Y",
  outOfService: "N",
  outOfServiceDate: null,
  safetyRating: "Satisfactory",
};

export const RAW_CARRIER_BROKER = {
  dotNumber: 2000001,
  mcNumber: "654321",
  legalName: "SUNSET MOVING BROKERAGE LLC",
  dbaName: "SUNSET MOVING",
  allowToOperate: "Y",
  outOfService: "N",
  outOfServiceDate: null,
  safetyRating: null,
};

export const RAW_CARRIER_NOT_AUTHORIZED = {
  dotNumber: 3000001,
  mcNumber: null,
  legalName: "REVOKED CARRIER LLC",
  dbaName: null,
  allowToOperate: "N",
  outOfService: "N",
  outOfServiceDate: null,
};

export const RAW_CARRIER_OUT_OF_SERVICE = {
  dotNumber: 4000001,
  mcNumber: "777777",
  legalName: "GROUNDED MOVERS INC",
  dbaName: null,
  allowToOperate: "N",
  outOfService: "Y",
  outOfServiceDate: "3/15/2026",
};

export const RAW_AUTHORITY_CARRIER_ONLY = {
  commonAuthorityStatus: "A",
  contractAuthorityStatus: "N",
  brokerAuthorityStatus: "N",
};

export const RAW_AUTHORITY_BROKER_ONLY = {
  commonAuthorityStatus: "N",
  contractAuthorityStatus: "N",
  brokerAuthorityStatus: "A",
};

export const RAW_AUTHORITY_CARRIER_AND_BROKER = {
  commonAuthorityStatus: "A",
  contractAuthorityStatus: "N",
  brokerAuthorityStatus: "A",
};

export const RAW_AUTHORITY_ALL_INACTIVE = {
  commonAuthorityStatus: "I",
  contractAuthorityStatus: "I",
  brokerAuthorityStatus: "I",
};

export const RAW_CARGO_WITH_HOUSEHOLD_GOODS = [
  { cargoClassDesc: "General Freight" },
  { cargoClassDesc: "Household Goods" },
];

export const RAW_CARGO_WITHOUT_HOUSEHOLD_GOODS = [
  { cargoClassDesc: "General Freight" },
  { cargoClassDesc: "Motor Vehicles" },
];

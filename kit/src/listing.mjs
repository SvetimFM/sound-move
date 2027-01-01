// Parse one hand-selected agency detail block. This is transcription only.
// Reject an unfamiliar shape instead of hunting for a plausible number.
// The only output is a short-lived candidate for the independent worksheet.
import * as DateText from "./daychange.mjs";

export const layout = {
  company: "UTC Company Details",
  basic: "Basic Information",
  business: "UTC ID|Company Name|UBI|DBA(s)|Industries (code)|Status",
  contacts: "Company Contacts",
  contact: "Contact Type|Name|Title|Phone|Fax|Email",
  address: "Company Address",
  location: "Address Type|Address",
  permits: "Permits / Industry",
  permit: "Code|Industry|Status|USDOT|Active Permit(s)|Perm or Temp",
  transport: "Household Goods Carriers (207)",
  freight: "Motor Freight Carrier (200)",
  overview: "Company Details",
  // Used only for a read-only comparison. A CC number never becomes
  // a proposed field or a permit row in the quick checker.
  comparedPermit:
    "^207[|]HOUSEHOLD GOODS CARRIERS[|](ACTIVE|CANCELED|CANCELLED|INACTIVE|REVOKED|SUSPENDED)[|][0-9]{0,10}[|]((?:T?HG|CC)[0-9]{3,8})[|](PERMANENT|TEMPORARY)$",
  printedPermit: "^(T?HG|CC)[ -]?#? ?([0-9]{3,8})$",
  freightProof:
    "^200[|]Motor Freight Carrier[|](?:Active|Canceled|Cancelled|Inactive|Revoked|Suspended)[|][0-9]{0,10}[|]CC[0-9]{3,8}[|]Permanent$",
  // Match only the household goods statement on FMCSA's mover search detail page.
  heading: "^(.{1,256}) \\(U\\.S\\. DOT# ([0-9]{1,10})\\) is (.+)\\.$",
  notice: "^A household goods motor carrier transports [^:]{0,650}carrier\\.$",
  asOf: "^The data is from ([0-9]{1,2})/([0-9]{1,2})/([0-9]{4})$",
  usLabels: "^(Name|USDOT Number|MC #|FF #|Address|Mailing Address|Telephone|Fax) *: *(.*)$",
};
export const statements = {
  carrierText: "authorized by FMCSA to transport Household Goods",
  brokerText: "authorized by FMCSA to arrange transportation of Household Goods",
  mixedText:
    "authorized by FMCSA to transport and/or arrange the transportation of Household Goods",
  negativeText:
    "NOT authorized by FMCSA to transport or arrange the transportation of Household Goods",
};

const tidy = (line) => line.replace(/ +/g, " ").replace(/^ | $/g, "");
const flat = (line) => tidy(line.replaceAll("\t", " "));
function rows(raw) {
  if (typeof raw !== "string" || !raw || raw.length > 16384) return null;
  if (/[<>\p{Cc}\p{Cf}\p{Cs}\p{Zl}\p{Zp}]/u.test(raw.replace(/[\r\n\t]/g, ""))) return null;
  const lines = raw
    .replaceAll("\u00a0", " ")
    .normalize("NFC")
    .split(/\r\n?|\n/);
  if (lines.length > 96 || lines.some((line) => line.length > 1024)) return null;
  return lines.map(tidy).filter((line) => flat(line));
}

function washington(lines, canonical, permitRow) {
  let index = 0;
  const next = () => lines[index++] ?? "";
  let top = null;
  if (lines[index] === layout.company) {
    index++;
    top = next();
  }
  if (next() !== layout.basic) return null;
  const separator = lines[index]?.includes("\t") ? "\t" : "|";
  const split = (line) => line.split(separator).map(tidy);
  if (lines.some((line) => line.includes(separator === "|" ? "\t" : "|"))) return null;
  function headers(expected) {
    if (split(next()).join("|") !== expected) return false;
    const row = split(lines[index] ?? "");
    if (row.length === expected.split("|").length && row.every((cell) => /^-{3,}$/.test(cell)))
      index++;
    return true;
  }

  if (!headers(layout.business)) return null;
  // A cell listing multiple industries may add line breaks. Never discard empty columns.
  const end = lines.indexOf(layout.contacts, index);
  if (end <= index || end > index + 4) return null;
  const business = split(lines.slice(index, end).join(" "));
  index = end + 1;
  const [id, name, ubi, , industry, status] = business;
  if (
    business.length !== 6 ||
    !/^[0-9]{1,10}$/.test(id) ||
    !/^(?:[0-9]{9})?$/.test(ubi) ||
    !canonical("name", name) ||
    (top !== null && canonical("name", top) !== canonical("name", name)) ||
    ![
      layout.transport,
      `${layout.freight} ${layout.transport}`,
      `${layout.transport} ${layout.freight}`,
    ].includes(industry) ||
    !["Active", "Inactive", "Canceled", "Cancelled", "Revoked", "Suspended"].includes(status)
  )
    return null;

  if (!headers(layout.contact)) return null;
  let primary = false,
    phone = null;
  while (index < lines.length && ![layout.address, layout.permits].includes(lines[index])) {
    const cells = split(next());
    const [type, person, title, office, fax, email] = cells;
    if (
      cells.length !== 6 ||
      !/^[A-Za-z -]+$/.test(type) ||
      /[0-9]{3}/.test(person + title) ||
      (email && !/^[^\s@]+@[^\s@]+$/.test(email)) ||
      (fax && !canonical("phone", fax))
    )
      return null;
    if (type.toLowerCase() !== "primary") continue;
    if (primary) return null;
    primary = true;
    if (canonical("phone", office)) phone = office;
  }
  if (lines[index] === layout.address) {
    index++;
    if (!headers(layout.location)) return null;
    while (index < lines.length && lines[index] !== layout.permits) {
      const cells = split(next());
      if (
        cells.length !== 2 ||
        !["Mailing Address", "Physical Address", "Records Address"].includes(cells[0])
      )
        return null;
    }
  }
  if (next() !== layout.permits || !headers(layout.permit)) return null;
  const household = [],
    freight = [];
  for (; index < lines.length; ) {
    const line = next(),
      cells = split(line);
    if (cells.length !== 6) return null;
    if (
      cells[0] === "200" &&
      cells[1] === "Motor Freight Carrier" &&
      industry.includes(layout.freight) &&
      /^CC[0-9]{3,12}$/.test(cells[4])
    ) {
      freight.push(cells.join("|"));
      continue;
    }
    if (cells[0] !== "207" || household.length >= 6) return null;
    household.push(line);
  }
  const accountInactive = status !== "Active";
  if (household.length > 1) {
    if (freight.length > 1 || !freight.every((line) => new RegExp(layout.freightProof).test(line)))
      return null;
    const rows = [];
    for (const line of household) {
      const values = split(line).join("|");
      if (/[^\x20-\x7e]/.test(values)) return null;
      const parts = new RegExp(layout.comparedPermit).exec(values.toUpperCase());
      if (!parts || !/[1-9]/.test(parts[2])) return null;
      const [, original, permit, term] = parts;
      const status = original === "CANCELLED" ? "canceled" : original.toLowerCase();
      const temporary = term === "TEMPORARY";
      if (
        temporary !== permit.startsWith("THG") ||
        rows.some((r) => r.permit === permit && r.status === status)
      )
        return null;
      rows.push({ permit, status, temporary });
    }
    // No listing or company details can be recovered from this result.
    return { record: null, multiple: { accountInactive, rows } };
  }
  if (household.length !== 1) return null;
  const permit = permitRow(household[0]);
  if (!permit || permit.temporary !== permit.permit.startsWith("THG")) return null;
  return {
    record: {
      name,
      number: permit.permit,
      phone,
      kind: "permitText",
      permit,
      accountInactive,
    },
    multiple: null,
  };
}

// Compare what was written, including its prefix. Do not pick one row.
// Only an index into the public rows survives. No input is echoed.
export function comparePermits(multiple, raw) {
  const text =
    typeof raw === "string" && raw.length <= 40 && !/[^\x20-\x7e]/.test(raw)
      ? tidy(raw).toUpperCase()
      : "";
  const parts = new RegExp(layout.printedPermit).exec(text);
  if (!parts || !/[1-9]/.test(parts[2])) return { note: "severalPaper", indices: [] };
  const number = parts[1] + parts[2];
  const indices = multiple.rows.flatMap((row, i) => (row.permit === number ? [i] : []));
  const note =
    indices.length === 0
      ? "severalAbsent"
      : indices.length > 1
        ? "severalConflict"
        : multiple.rows[indices[0]].status !== "active"
          ? "severalRestricted"
          : "severalFound";
  return { note, indices };
}

// FMCSA's printed US calendar day is neither the person's verification
// time nor an expiration date. No parsing through local midnight.
function postedDay(tokens) {
  if (!tokens) return Object.freeze({ kind: "missing" });
  const month = Number(tokens[1]),
    day = Number(tokens[2]),
    year = Number(tokens[3]);
  const leap = year % 4 === 0 && (year % 100 !== 0 || year % 400 === 0);
  const limit = [0, 31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month] ?? 0;
  if (!year || day < 1 || day > limit) return Object.freeze({ kind: "impossible" });
  return Object.freeze({ kind: "dated", year, month, day });
}

export function dataDate(stamp, lang, now = new Date()) {
  if (!stamp) return null;
  if (stamp.kind !== "dated")
    return { note: stamp.kind === "missing" ? "dataMissing" : "dataInvalid", label: null };
  const { year, month, day } = stamp;
  const es = lang === "es";
  const name = DateText.vocabulary[es ? "meses" : "months"].split(" ")[month - 1];
  const label = es
    ? `${day} de ${name} de ${year}`
    : `${name[0].toUpperCase()}${name.slice(1)} ${day}, ${year}`;
  const today = now.getFullYear() * 10000 + (now.getMonth() + 1) * 100 + now.getDate();
  const future = year * 10000 + month * 100 + day > today;
  return { label, note: future ? "dataFuture" : "dataCurrent" };
}

function federal(lines, canonical) {
  const table = lines.map(flat);
  let index = 0;
  const statement = new RegExp(layout.heading);
  const title = statement.test(table[0]) ? null : table[index++];
  const header = statement.exec(table[index++] ?? "");
  if (!header) return null;
  const [, company, number, text] = header;
  const key = canonical("name", company);
  const kind = Object.keys(statements).find((k) => statements[k] === text);
  if (
    !key ||
    (title !== null && canonical("name", title) !== key) ||
    !kind ||
    !canonical("us", number)
  )
    return null;
  const notice = table[index] ?? "";
  if (new RegExp(layout.notice).test(notice)) {
    if (/authoriz|USDOT|U\.S\. DOT|NOT |Telephone|Company Details/i.test(notice)) return null;
    index++;
  }
  const dateLine = new RegExp(layout.asOf).exec(table[index] ?? "");
  if (dateLine) index++;
  if (table[index++] !== layout.overview) return null;
  const fields = new RegExp(layout.usLabels);
  const entries = {};
  const labels = [
    "Name",
    "USDOT Number",
    "MC #",
    "FF #",
    "Address",
    "Mailing Address",
    "Telephone",
    "Fax",
  ];
  let current = -1;
  for (; index < table.length; index++) {
    const s = table[index],
      match = fields.exec(s);
    if (match) {
      const [, label, value] = match;
      if (labels.indexOf(label) <= current) return null;
      current = labels.indexOf(label);
      entries[label] = [value];
    } else {
      // A page can place the value on a new line or split a postal address.
      const name = labels[current],
        parts = entries[name];
      if (
        !parts ||
        (name === "Address" || name === "Mailing Address"
          ? parts.length >= 5
          : parts.length !== 1 || parts[0] !== "")
      )
        return null;
      parts.push(s);
    }
    if (
      s.includes("|") ||
      /authoriz|U\.S\. DOT|Company Details|Household Goods|^The data is from/i.test(s) ||
      (!match && s.includes(":"))
    )
      return null;
  }
  const value = (label) => tidy(entries[label]?.join(" ") ?? "");
  const name = value("Name"),
    phone = value("Telephone");
  if (
    !Object.hasOwn(entries, "Telephone") ||
    canonical("name", name) !== key ||
    value("USDOT Number") !== number
  )
    return null;
  if (
    !["MC #", "FF #"].every((k) => /^[0-9]{0,12}$/.test(value(k))) ||
    (value("Fax") && !canonical("phone", value("Fax")))
  )
    return null;
  return {
    name,
    number,
    phone: canonical("phone", phone) ? phone : null,
    kind,
    stamp: postedDay(dateLine),
    permit: null,
    accountInactive: false,
  };
}
export function select(route, raw, canonical, permitRow) {
  const lines = rows(raw);
  if (!lines?.length) return null;
  if (route === "wa") return washington(lines, canonical, permitRow);
  if (route === "us") {
    const record = federal(lines, canonical);
    return record ? { record, multiple: null } : null;
  }
  return null;
}

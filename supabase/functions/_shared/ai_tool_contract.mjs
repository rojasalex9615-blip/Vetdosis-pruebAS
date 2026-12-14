// Provider-neutral proposals only. Never execute clinical calculations here.
const routes = new Set(["vademecum", "calculators", "laboratory", "agenda"]);
export function validateToolProposal(raw) {
  if (!raw || typeof raw !== "object" || Array.isArray(raw) ||
      Object.keys(raw).sort().join(",") !== "arguments,name") throw Error("invalid_tool");
  const a = raw.arguments;
  if (!a || typeof a !== "object" || Array.isArray(a)) throw Error("invalid_arguments");
  const keys = Object.keys(a).sort().join(",");
  if (raw.name === "catalog_search" && keys === "query" &&
      typeof a.query === "string" && a.query.trim().length > 0 && a.query.length <= 120) {
    return {name: raw.name, arguments: {query: a.query.trim()}};
  }
  if (raw.name === "open_module" && keys === "route" && routes.has(a.route)) {
    return {name: raw.name, arguments: {route: a.route}};
  }
  // Calculator navigation only; dose inputs must be verified in existing UI.
  if (raw.name === "open_calculator" && keys === "") {
    return {name: raw.name, arguments: {}};
  }
  throw Error("invalid_tool");
}

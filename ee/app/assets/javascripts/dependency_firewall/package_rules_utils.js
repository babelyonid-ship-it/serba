import { PACKAGE_RULE_ALLOW, PACKAGE_RULE_DENY, SOURCE_RELATIONSHIP_DIRECT } from './constants';

const RULE_ORDER = [PACKAGE_RULE_DENY, PACKAGE_RULE_ALLOW];

export const sourcePath = (source) =>
  source?.project?.fullPath ?? source?.namespace?.fullPath ?? null;

export const isDefinedHere = (rule) => rule?.sourceRelationship === SOURCE_RELATIONSHIP_DIRECT;

const toRows = ({ rule, entries, ruleKind, idPrefix }) =>
  (entries || []).map((entry, index) => ({
    id: `${idPrefix}${index}`,
    rule: ruleKind,
    name: entry.name,
    version: entry.version,
    reason: entry.reason,
    referenceLink: entry.referenceLink,
    policyName: rule.policyName,
    source: rule.source,
    sourceRelationship: rule.sourceRelationship,
  }));

/**
 * The API returns one row per rule; the Package rules tab lists one row per entry.
 * Only enabled policies are in effect, so disabled ones are left out.
 */
export const toPackageRules = (ruleActivity) =>
  (ruleActivity || [])
    .filter((rule) => rule.enabled)
    .flatMap((rule) => [
      ...toRows({
        rule,
        entries: rule.packageVersionEntries,
        ruleKind: PACKAGE_RULE_DENY,
        idPrefix: `${rule.id}:`,
      }),
      ...toRows({
        rule,
        entries: rule.allowedPackageVersionEntries,
        ruleKind: PACKAGE_RULE_ALLOW,
        idPrefix: `${rule.id}:allowed:`,
      }),
    ])
    .sort(
      (a, b) =>
        a.name.localeCompare(b.name) ||
        a.version.localeCompare(b.version, undefined, { numeric: true }) ||
        RULE_ORDER.indexOf(a.rule) - RULE_ORDER.indexOf(b.rule) ||
        (a.policyName ?? '').localeCompare(b.policyName ?? ''),
    );

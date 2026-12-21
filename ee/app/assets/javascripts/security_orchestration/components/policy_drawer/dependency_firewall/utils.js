import { n__, s__, sprintf } from '~/locale';
import {
  AGE_PURL_TYPE_LABELS,
  RULE_TYPE_AGE,
  RULE_TYPE_LICENSE,
  RULE_TYPE_MALICIOUS,
  RULE_TYPE_PACKAGE_VERSION,
  RULE_TYPE_RISK_SEVERITY,
} from 'ee/security_orchestration/components/policy_editor/dependency_firewall/constants';
import {
  buildAgeOverrideRows,
  isGlobalAgeEntry,
} from 'ee/security_orchestration/components/policy_editor/dependency_firewall/rule/age_rule_utils';

const humanizeExceptions = (exceptions) =>
  (exceptions || []).map((exception) => exception.purl || exception.id).filter(Boolean);

const exceptionsCriteria = (exceptions) =>
  exceptions.length
    ? [
        sprintf(s__('SecurityOrchestration|Except for: %{exceptions}.'), {
          exceptions: exceptions.join(', '),
        }),
      ]
    : [];

const buildLicenseRule = (rule) => {
  const isDenied = Boolean(rule.denied?.length);
  const licenses = isDenied ? rule.denied : rule.allowed || [];
  const exceptions = humanizeExceptions(rule.exceptions);

  return {
    subheader: s__(
      'SecurityOrchestration|This policy applies when the license for a dependency matches any of the following criteria:',
    ),
    isDenied,
    items: licenses.map((license) => ({
      license: { text: license.name, value: license.name },
      exceptions,
    })),
  };
};

const buildMaliciousRule = (rule) => {
  const exceptions = humanizeExceptions(rule.exceptions);

  return {
    subheader: exceptions.length
      ? sprintf(
          s__(
            'SecurityOrchestration|This policy applies when a dependency is flagged as malicious, except for: %{exceptions}.',
          ),
          { exceptions: exceptions.join(', ') },
        )
      : s__('SecurityOrchestration|This policy applies when a dependency is flagged as malicious.'),
  };
};

const buildRiskSeverityRule = (rule) => {
  const criteriaList = (rule.denied || []).map(({ severity, threshold }) =>
    sprintf(
      s__(
        'SecurityOrchestration|Risk severity is %{severity} with a risk score of more than %{threshold}.',
      ),
      { severity, threshold },
    ),
  );

  return {
    subheader: s__(
      'SecurityOrchestration|This policy applies when the risk severity for a dependency matches any of the following criteria:',
    ),
    criteriaList: [...criteriaList, ...exceptionsCriteria(humanizeExceptions(rule.exceptions))],
  };
};

const toPackageVersionItems = (entries) =>
  (entries || []).map(({ name, version, reason, reference_link: referenceLink }) => ({
    name,
    version,
    reason,
    referenceLink,
  }));

const buildPackageVersionRule = (rule) => ({
  deniedPackages: toPackageVersionItems(rule.denied),
  allowedPackages: toPackageVersionItems(rule.allowed),
});

const ageEcosystemsText = (entries) =>
  entries.map(({ purl_type: purlType }) => AGE_PURL_TYPE_LABELS[purlType] || purlType).join(', ');

const buildAgeRule = (rule) => {
  const denied = rule.denied || [];
  const globalEntry = denied.find(isGlobalAgeEntry);
  // Grouped like the editor's rows, so both list the same ecosystems together.
  const overrideLines = buildAgeOverrideRows(denied).map(({ newer_than: days, entries }) =>
    sprintf(
      n__(
        'SecurityOrchestration|%{ecosystems}: published less than %{days} day ago.',
        'SecurityOrchestration|%{ecosystems}: published less than %{days} days ago.',
        Number(days) || 0,
      ),
      { ecosystems: ageEcosystemsText(entries), days },
    ),
  );

  return {
    subheader: globalEntry
      ? sprintf(
          n__(
            'SecurityOrchestration|Filter out versions published less than %{days} day ago.',
            'SecurityOrchestration|Filter out versions published less than %{days} days ago.',
            Number(globalEntry.newer_than) || 0,
          ),
          { days: globalEntry.newer_than },
        )
      : s__('SecurityOrchestration|Filter out versions in these ecosystems:'),
    criteriaList: [...overrideLines, ...exceptionsCriteria(humanizeExceptions(rule.exceptions))],
  };
};

const buildUnsupportedRule = () => ({
  subheader: s__(
    "SecurityOrchestration|This policy applies to a rule type that can't be displayed yet.",
  ),
});

export const humanizeRule = (
  rule,
  { packageVersionEnabled = false, ageRuleEnabled = false } = {},
) => {
  switch (rule.type) {
    case RULE_TYPE_MALICIOUS:
      return buildMaliciousRule(rule);
    case RULE_TYPE_RISK_SEVERITY:
      return buildRiskSeverityRule(rule);
    case RULE_TYPE_PACKAGE_VERSION:
      return packageVersionEnabled ? buildPackageVersionRule(rule) : buildUnsupportedRule();
    case RULE_TYPE_AGE:
      return ageRuleEnabled ? buildAgeRule(rule) : buildUnsupportedRule();
    case RULE_TYPE_LICENSE:
    case null:
    case undefined:
      return buildLicenseRule(rule);
    default:
      return buildUnsupportedRule();
  }
};

export const humanizeRules = (rules, options = {}) => {
  let lastSubheaderShown;

  return (rules || []).map((rule, index) => {
    const humanized = { key: `${index}-${JSON.stringify(rule)}`, ...humanizeRule(rule, options) };

    const hasVisibleContent = humanized.items?.length || humanized.criteriaList?.length;

    if (hasVisibleContent && humanized.subheader === lastSubheaderShown) {
      humanized.subheader = '';
    } else {
      lastSubheaderShown = humanized.subheader;
    }

    return humanized;
  });
};

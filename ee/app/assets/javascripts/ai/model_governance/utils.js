import { getPreferredLocales, s__, sprintf } from '~/locale';
import {
  REASONS,
  RULE_FAMILY,
  RULE_MODEL,
  RULE_PROVENANCE,
  RULE_PROVIDER,
  STATUS_ALLOWED,
  STATUS_BLOCKED,
} from './constants';

/**
 * The lists of one level's model boundary, as the page edits them.
 * @typedef {Object} Draft
 * @property {string[]} excludedDeveloperCountries ISO 3166-1 alpha-2 codes.
 * @property {string[]} blockedFamilies
 * @property {string[]} blockedProviders
 * @property {Object<string, string>} blockedModels Each blocked base model's reason: COST, NO_ZDR or OTHER.
 */

/**
 * One level of the boundary chain: its lists and the path of the group or project that set them.
 * @typedef {Draft & { setBy: string }} Level
 */

/**
 * The model, its blocking rule and that rule's setter.
 * @typedef {Object} Result
 * @property {string} status STATUS_ALLOWED or STATUS_BLOCKED.
 * @property {?string} rule One of the RULE_* constants, or null when allowed.
 * @property {?string} setBy The path of the level that set the rule, or null when allowed.
 */

export const PROVENANCE_COUNTRIES = ['CN', 'US'];

export const DEFAULT_REASON = 'COST';

const byText = (a, b) => a.localeCompare(b);

export const sortedModels = (nodes) => [...nodes].sort((a, b) => byText(a.name, b.name));

export const countryName = (code) => {
  if (!code) return null;

  try {
    // GitLab writes a language with an underscore (pt_BR), which Intl rejects.
    const locales = getPreferredLocales().map((locale) => locale.replace(/_/g, '-'));
    return new Intl.DisplayNames(locales, { type: 'region' }).of(code) || code;
  } catch {
    return code;
  }
};

const reasonText = (reason) => REASONS.find(({ value }) => value === reason)?.text || reason;

/**
 * The draft of a saved boundary. It holds every saved entry, including ones the page has no control for, so a save
 * sends them back.
 * @param {Object} boundary The `aiModelBoundary` the query returns.
 * @returns {Draft}
 */
export const draftFromBoundary = (boundary) => ({
  excludedDeveloperCountries: boundary.excludedDeveloperCountries.map(({ country }) => country),
  blockedFamilies: boundary.blockedFamilies.map(({ family }) => family),
  blockedProviders: boundary.blockedProviders.map(({ provider }) => provider),
  blockedModels: Object.fromEntries(
    boundary.blockedModels.map(({ baseModel, reason }) => [baseModel, reason]),
  ),
});

const sameValues = (a, b) => {
  const values = new Set(b);
  return a.length === b.length && a.every((value) => values.has(value));
};

const sameReasons = (a, b) => {
  const keys = Object.keys(a);
  return keys.length === Object.keys(b).length && keys.every((key) => a[key] === b[key]);
};

/**
 * Whether two drafts hold the same entries, in any order.
 * @param {Draft} a
 * @param {Draft} b
 * @returns {boolean}
 */
export const sameDraft = (a, b) =>
  sameValues(a.excludedDeveloperCountries, b.excludedDeveloperCountries) &&
  sameValues(a.blockedFamilies, b.blockedFamilies) &&
  sameValues(a.blockedProviders, b.blockedProviders) &&
  sameReasons(a.blockedModels, b.blockedModels);

/**
 * The `aiModelBoundaryUpdate` input that saves a draft.
 * @param {Object} target The level to save: `{ fullPath }`.
 * @param {Draft} draft
 * @returns {Object}
 */
export const mutationInput = (target, draft) => ({
  ...target,
  excludedDeveloperCountries: draft.excludedDeveloperCountries,
  blockedFamilies: draft.blockedFamilies,
  blockedProviders: draft.blockedProviders,
  blockedModels: Object.entries(draft.blockedModels).map(([baseModel, reason]) => ({
    baseModel,
    reason,
  })),
});

// The top-most level that blocks each value, as Ai::ModelBoundary::Chain#union keeps it.
const settersOf = (levels, key) => {
  const setters = new Map();
  levels.forEach(({ setBy, ...lists }) => {
    const values = key === 'blockedModels' ? Object.keys(lists[key]) : lists[key];
    values.forEach((value) => {
      if (!setters.has(value)) setters.set(value, setBy);
    });
  });
  return setters;
};

const firstSetter = (setters) => setters.values().next().value;

/**
 * The first rule that blocks a model, as {@link Ai::ModelBoundary::Chain#blocking_rule} finds it on the server. A
 * model with no recorded family or country is blocked by the top-most rule of that kind.
 * @param {Object} model A node of the boundary's `models` connection.
 * @param {Level[]} levels The chain, top-down.
 * @returns {Result}
 */
export const blockingRule = (model, levels) => {
  const families = settersOf(levels, 'blockedFamilies');
  const countries = settersOf(levels, 'excludedDeveloperCountries');
  const providers = settersOf(levels, 'blockedProviders');
  const models = settersOf(levels, 'blockedModels');
  const order = levels.map(({ setBy }) => setBy);

  const familySetter = () => {
    if (!families.size) return null;
    return model.family ? families.get(model.family) : firstSetter(families);
  };

  const provenanceSetter = () => {
    if (!countries.size) return null;
    return model.developerCountry == null
      ? firstSetter(countries)
      : countries.get(model.developerCountry);
  };

  const providerSetter = () => {
    if (!model.providers.length) return null;

    const setters = model.providers.map((provider) => providers.get(provider));
    if (setters.some((setter) => !setter)) return null;

    return setters.reduce((lowest, setter) =>
      order.indexOf(setter) > order.indexOf(lowest) ? setter : lowest,
    );
  };

  const checks = [
    [RULE_FAMILY, familySetter],
    [RULE_MODEL, () => models.get(model.baseModel)],
    [RULE_PROVENANCE, provenanceSetter],
    [RULE_PROVIDER, providerSetter],
  ];

  for (const [rule, setter] of checks) {
    const setBy = setter();
    if (setBy) return { status: STATUS_BLOCKED, rule, setBy };
  }

  return { status: STATUS_ALLOWED, rule: null, setBy: null };
};

/**
 * Each model's result under a chain, keyed by base model.
 * @param {Object[]} nodes The boundary's `models` nodes.
 * @param {Level[]} levels The chain, top-down.
 * @returns {Object<string, Result>}
 */
export const evaluateModels = (nodes, levels) =>
  Object.fromEntries(nodes.map((node) => [node.baseModel, blockingRule(node, levels)]));

/**
 * The family, provenance or provider rule that blocks a model, leaving out a block of the model itself.
 * @param {Object} model A node of the boundary's `models` connection.
 * @param {Level[]} levels The chain, top-down.
 * @returns {?string} One of the RULE_* constants, or null when no such rule blocks the model.
 */
export const ruleCovering = (model, levels) =>
  blockingRule(
    model,
    levels.map((level) => ({ ...level, blockedModels: {} })),
  ).rule;

/**
 * Every provider a level of the chain blocks.
 * @param {Level[]} levels The chain, top-down.
 * @returns {Set<string>}
 */
export const blockedProvidersOf = (levels) =>
  new Set(levels.flatMap(({ blockedProviders }) => blockedProviders));

export const allowedCount = (results) =>
  Object.values(results).filter(({ status }) => status === STATUS_ALLOWED).length;

/**
 * Why a blocked model is blocked, as the start of its Status line.
 * @param {Object} model A node of the boundary's `models` connection.
 * @param {Result} result The model's result.
 * @param {Draft} draft The level's draft, for a model block's reason.
 * @returns {string}
 */
export const blockedWhy = (model, { rule }, draft) => {
  switch (rule) {
    case RULE_FAMILY:
      return model.family
        ? sprintf(
            s__('ModelBoundary|%{family} models are blocked'),
            { family: model.family },
            false,
          )
        : s__('ModelBoundary|Family not recorded');
    case RULE_MODEL:
      return draft.blockedModels[model.baseModel]
        ? sprintf(
            s__('ModelBoundary|Reason: %{reason}'),
            {
              reason: reasonText(draft.blockedModels[model.baseModel]),
            },
            false,
          )
        : s__('ModelBoundary|This model is blocked');
    case RULE_PROVENANCE:
      return model.developerCountry
        ? sprintf(
            s__('ModelBoundary|Developed in %{country}'),
            {
              country: countryName(model.developerCountry),
            },
            false,
          )
        : s__('ModelBoundary|Developer country not recorded');
    case RULE_PROVIDER:
      return s__('ModelBoundary|No allowed provider');
    default:
      return '';
  }
};

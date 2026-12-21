// Every feature flag the app reads, by the name `push_frontend_feature_flag` gives it.
// `Explore::GitlabIntelligenceController` pushes each of them.
export const FEATURE_FLAGS = Object.freeze({
  ANALYTICS_DASHBOARD_THEMES: 'analyticsDashboardThemes',
});

const DECLARED_FEATURE_FLAGS = new Set(Object.values(FEATURE_FLAGS));

/**
 * Reads a declared feature flag from the page's `gon.features`.
 *
 * @param {string} flag One of `FEATURE_FLAGS`. Any other flag throws, so it is declared first.
 * @returns {boolean}
 */
export const isFeatureFlagEnabled = (flag) => {
  if (!DECLARED_FEATURE_FLAGS.has(flag)) {
    throw new Error(`Undeclared feature flag: ${flag}`);
  }

  return Boolean(window.gon?.features?.[flag]);
};

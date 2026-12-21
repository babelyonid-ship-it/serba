import setWindowLocation from 'helpers/set_window_location_helper';
import registrySettingsBundle from '~/packages_and_registries/settings/project/registry_settings_bundle';
import cleanupTagsBundle from '~/packages_and_registries/settings/project/registry_settings_cleanup_tags_bundle';
import { setFeatureFlags } from 'ee_jest/integration/helpers/setup_utils';
import { registerBootstrappedApp } from 'ee_jest/integration/helpers/test_helpers';
import { resetRegistrySettingsState } from './handlers';

export const PROJECT_FULL_PATH = 'registry-settings-fixtures/settings-project';
export const PROJECT_SETTINGS_PATH = `/${PROJECT_FULL_PATH}/-/settings/packages_and_registries`;
export const CLEANUP_SETTINGS_PATH = `${PROJECT_SETTINGS_PATH}/cleanup_image_tags`;

const DEFAULT_PROJECT_SETTINGS_DATASET = {
  isAdmin: 'false',
  enableHistoricEntries: 'true',
  projectPath: PROJECT_FULL_PATH,
  adminSettingsPath: '/admin/application_settings/ci_cd',
  cleanupSettingsPath: CLEANUP_SETTINGS_PATH,
  helpPagePath: '/help/administration/packages/container_registry_metadata_database.md',
  isContainerRegistryMetadataDatabaseEnabled: 'true',
  showContainerRegistrySettings: 'true',
  showPackageRegistrySettings: 'true',
  showDependencyProxySettings: 'false',
};

export const PACKAGE_REGISTRY_SECTION_ID = 'package-registry-settings';
export const CONTAINER_REGISTRY_SECTION_ID = 'container-registry-settings';

// Settings blocks start collapsed and role queries skip hidden content, so a block opens via its URL hash.
export function mountProjectRegistrySettings(overrides = {}, expandedSectionId = null) {
  resetRegistrySettingsState();
  setFeatureFlags({
    containerRegistryProtectedContainersDelete: true,
    packagesProtectedPackagesDelete: true,
  });
  setWindowLocation(
    expandedSectionId ? `${PROJECT_SETTINGS_PATH}#${expandedSectionId}` : PROJECT_SETTINGS_PATH,
  );

  const el = document.createElement('div');
  el.id = 'js-registry-settings';
  Object.assign(el.dataset, DEFAULT_PROJECT_SETTINGS_DATASET, overrides);
  document.body.appendChild(el);

  return registerBootstrappedApp(registrySettingsBundle());
}

const DEFAULT_CLEANUP_TAGS_DATASET = {
  isAdmin: 'false',
  enableHistoricEntries: 'true',
  projectPath: PROJECT_FULL_PATH,
  adminSettingsPath: '/admin/application_settings/ci_cd#js-registry-settings',
  projectSettingsPath: PROJECT_SETTINGS_PATH,
  tagsRegexHelpPagePath:
    '/help/user/packages/container_registry/reduce_container_registry_storage.md',
  helpPagePath: '/help/user/packages/container_registry/reduce_container_registry_storage.md',
};

export function mountProjectCleanupTags(overrides = {}) {
  setWindowLocation(CLEANUP_SETTINGS_PATH);

  const el = document.createElement('div');
  el.id = 'js-registry-settings-cleanup-image-tags';
  Object.assign(el.dataset, DEFAULT_CLEANUP_TAGS_DATASET, overrides);
  document.body.appendChild(el);

  return registerBootstrappedApp(cleanupTagsBundle());
}

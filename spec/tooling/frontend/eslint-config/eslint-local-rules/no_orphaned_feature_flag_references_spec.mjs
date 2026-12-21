import { vi } from 'vitest';
import { RuleTester } from 'eslint';
import { noOrphanedFeatureFlagReferences } from '../../../../../tooling/eslint-config/eslint-local-rules/no_orphaned_feature_flag_references';

vi.mock('../../../../../tooling/eslint-config/eslint-local-rules/utils/feature_flag_utils.mjs', () => ({
  getAllFeatureFlags: () => ['defined_flag', 'other_flag'],
  convertFeatureFlagToCamelCase: (flag) =>
    flag.replace(/_([a-z])/g, (_, letter) => letter.toUpperCase()),
}));

const ruleTester = new RuleTester({
  languageOptions: { ecmaVersion: 2022, sourceType: 'module' },
});

const orphaned = (flagName) => ({
  message: `Feature flag "${flagName}" is not defined in any feature flag YAML files. This may be a reference to a removed feature flag.`,
});

ruleTester.run('no-orphaned-feature-flag-references', noOrphanedFeatureFlagReferences, {
  valid: [
    'this.glFeatures.definedFlag;',
    'glFeatures.definedFlag;',
    'this.glFeatures?.definedFlag;',
    'const { definedFlag, otherFlag } = this.glFeatures;',
    'const { definedFlag: isEnabled } = glFeatures;',
    'let definedFlag; ({ definedFlag } = this.glFeatures);',
    'const { glFeatures: { definedFlag } } = this;',
    'function f({ glFeatures: { definedFlag } }) { return definedFlag; }',
    'const { definedFlag, ...rest } = this.glFeatures;',
    'const { [key]: value } = this.glFeatures;',
    'const { undefinedFlag } = this.glLicensedFeatures;',
    'const { undefinedFlag } = this.otherObject;',
    'function f({ undefinedFlag } = this.otherObject) { return undefinedFlag; }',
    'function f({ otherObject: { undefinedFlag } = {} }) { return undefinedFlag; }',
  ],
  invalid: [
    {
      code: 'this.glFeatures.undefinedFlag;',
      errors: [orphaned('undefinedFlag')],
    },
    {
      code: 'glFeatures.undefinedFlag;',
      errors: [orphaned('undefinedFlag')],
    },
    {
      code: 'const { definedFlag, undefinedFlag } = this.glFeatures;',
      errors: [orphaned('undefinedFlag')],
    },
    {
      code: 'const { undefinedFlag: isEnabled } = glFeatures;',
      errors: [orphaned('undefinedFlag')],
    },
    {
      code: 'let undefinedFlag; ({ undefinedFlag } = this.glFeatures);',
      errors: [orphaned('undefinedFlag')],
    },
    {
      code: 'const { undefinedFlag = false } = this.glFeatures;',
      errors: [orphaned('undefinedFlag')],
    },
    {
      code: 'const { glFeatures: { undefinedFlag } } = this;',
      errors: [orphaned('undefinedFlag')],
    },
    {
      code: 'function f({ glFeatures: { undefinedFlag } }) { return undefinedFlag; }',
      errors: [orphaned('undefinedFlag')],
    },
    {
      code: 'const { firstFlag, secondFlag } = this.glFeatures;',
      errors: [orphaned('firstFlag'), orphaned('secondFlag')],
    },
    {
      code: 'function f({ glFeatures: { undefinedFlag } = {} }) { return undefinedFlag; }',
      errors: [orphaned('undefinedFlag')],
    },
    {
      code: 'const { glFeatures: { undefinedFlag } = {} } = this;',
      errors: [orphaned('undefinedFlag')],
    },
    {
      code: 'function f({ undefinedFlag } = this.glFeatures) { return undefinedFlag; }',
      errors: [orphaned('undefinedFlag')],
    },
  ],
});

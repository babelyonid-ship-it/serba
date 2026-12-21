import path from 'node:path';
import { RuleTester } from 'eslint';
import { describe, expect, it } from 'vitest';
import {
  MESSAGES,
  mfeNoMonolithTestHelpers,
} from '../../../../../tooling/eslint-config/eslint-local-rules/mfe_no_monolith_test_helpers.mjs';

const ROOT = path.resolve(import.meta.dirname, '../../../../..');
const SECURITY_POLICIES_ROOT = 'ee/spec/frontend/integration/security_policies';
const POLICY_STORE_ROOT = 'ee/spec/frontend/integration/policy_store';
const options = [{ suiteRoots: [POLICY_STORE_ROOT, SECURITY_POLICIES_ROOT] }];

const SPEC_FILE = path.join(ROOT, SECURITY_POLICIES_ROOT, 'list/policies_list_spec.js');
const SUITE_ROOT_FILE = path.join(ROOT, SECURITY_POLICIES_ROOT, 'handlers.js');
const POLICY_STORE_SPEC_FILE = path.join(ROOT, POLICY_STORE_ROOT, 'list/policy_store_list_spec.js');

const valid = (name, code, filename = SPEC_FILE) => ({ name, code, filename, options });

const invalid = (name, code, source) => ({
  name,
  code,
  filename: SPEC_FILE,
  options,
  errors: [{ messageId: 'noMonolithTestHelper', data: { source } }],
});

const ruleTester = new RuleTester({
  languageOptions: {
    ecmaVersion: 2022,
    sourceType: 'module',
    globals: { jest: 'readonly', require: 'readonly' },
  },
});

describe('mfe-no-monolith-test-helpers message', () => {
  it.each([
    '@gitlab/frontend-tests/integration',
    '@testing-library/vue',
    'test_support/dom_helpers.js',
    'test_support/harness.js',
  ])('names the replacement %s', (replacement) => {
    expect(MESSAGES.noMonolithTestHelper).toContain(replacement);
  });
});

ruleTester.run('mfe-no-monolith-test-helpers', mfeNoMonolithTestHelpers, {
  valid: [
    valid(
      'allows the frontend-tests integration package',
      "import { defineFixtureVariants } from '@gitlab/frontend-tests/integration';",
    ),
    valid('allows testing-library', "import { screen, within } from '@testing-library/vue';"),
    valid(
      'allows fixture data',
      "import policies from 'test_fixtures/ee/graphql/security_orchestration/policies.json';",
    ),
    valid(
      'allows EE product modules',
      "import { POLICY_TYPE_COMPONENT_OPTIONS } from 'ee/security_orchestration/components/constants';",
    ),
    valid('allows CE product modules', "import { s__ } from '~/locale';"),
    valid(
      'allows a relative import inside the suite root',
      "import { mountApp } from '../test_setup';",
    ),
    valid(
      'allows a relative import of the suite test_support files',
      "import { getText } from '../test_support/dom_helpers';",
    ),
    valid(
      'allows the relative import of the policy JSON schema',
      "import policySchema from '../../../../app/validators/json_schemas/security_orchestration_policy.json';",
      SUITE_ROOT_FILE,
    ),
    valid('allows jest.mock of a product module', "jest.mock('~/actioncable_consumer');"),
    valid(
      'allows a bare name that only shares a prefix with an alias',
      "import helpers from 'helpers'; import jestDom from 'jest-dom';",
    ),
    valid('ignores a non-literal jest.mock argument', 'jest.mock(modulePath);'),
    valid(
      'ignores a template literal with expressions',
      'jest.mock(`helpers/${name}`);', // eslint-disable-line no-template-curly-in-string
    ),
    {
      name: 'runs without options and still allows product modules',
      code: "import { s__ } from '~/locale';",
      filename: SPEC_FILE,
    },
  ],

  invalid: [
    invalid(
      'reports the helpers/ alias',
      "import { ignoreConsoleMessages } from 'helpers/console_watcher';",
      'helpers/console_watcher',
    ),
    invalid(
      'reports the jest/ alias',
      "import waitForPromises from 'jest/__helpers__/wait_for_promises';",
      'jest/__helpers__/wait_for_promises',
    ),
    invalid(
      'reports the ee_jest/ alias',
      "import { getText } from 'ee_jest/integration/helpers/test_helpers';",
      'ee_jest/integration/helpers/test_helpers',
    ),
    invalid(
      'reports the ee_else_ce_jest/ alias',
      "import { buildHandlers } from 'ee_else_ce_jest/integration/handlers';",
      'ee_else_ce_jest/integration/handlers',
    ),
    invalid(
      'reports the jh_jest/ alias',
      "import { foo } from 'jh_jest/integration/foo';",
      'jh_jest/integration/foo',
    ),
    invalid(
      'reports spec/test_constants',
      "import { TEST_HOST } from 'spec/test_constants';",
      'spec/test_constants',
    ),
    invalid(
      'reports a relative import into the integration helpers',
      "import { waitForElement } from '../../helpers/test_helpers';",
      '../../helpers/test_helpers',
    ),
    invalid(
      'reports a relative import into the integration core wrappers',
      "import { setFixtureData } from '../../core/fixture_utils';",
      '../../core/fixture_utils',
    ),
    invalid(
      "reports a relative import of the other suite's test_support",
      "import { getText } from '../../policy_store/test_support/dom_helpers';",
      '../../policy_store/test_support/dom_helpers',
    ),
    {
      ...invalid(
        'reports a monolith helper in the policy_store suite',
        "import { getText } from '../../helpers/test_helpers';",
        '../../helpers/test_helpers',
      ),
      filename: POLICY_STORE_SPEC_FILE,
    },
    invalid(
      'reports a side-effect import',
      "import 'helpers/local_storage_helper';",
      'helpers/local_storage_helper',
    ),
    invalid(
      'reports a named re-export',
      "export { getText } from 'ee_jest/integration/helpers/test_helpers';",
      'ee_jest/integration/helpers/test_helpers',
    ),
    invalid(
      'reports a namespace re-export',
      "export * from 'ee_jest/integration/helpers/test_helpers';",
      'ee_jest/integration/helpers/test_helpers',
    ),
    invalid(
      'reports a dynamic import',
      "const helpers = await import('ee_jest/integration/helpers/test_helpers');",
      'ee_jest/integration/helpers/test_helpers',
    ),
    invalid(
      'reports require',
      "const { getText } = require('ee_jest/integration/helpers/test_helpers');",
      'ee_jest/integration/helpers/test_helpers',
    ),
    invalid(
      'reports jest.mock',
      "jest.mock('helpers/console_watcher');",
      'helpers/console_watcher',
    ),
    invalid(
      'reports jest.requireActual',
      "const actual = jest.requireActual('ee_jest/integration/helpers/test_helpers');",
      'ee_jest/integration/helpers/test_helpers',
    ),
    invalid(
      'reports jest.doMock',
      "jest.doMock('helpers/console_watcher');",
      'helpers/console_watcher',
    ),
    invalid(
      'reports jest.requireMock',
      "const mocked = jest.requireMock('ee_jest/integration/helpers/test_helpers');",
      'ee_jest/integration/helpers/test_helpers',
    ),
    invalid(
      'reports jest.createMockFromModule',
      "const automock = jest.createMockFromModule('helpers/console_watcher');",
      'helpers/console_watcher',
    ),
    invalid(
      'reports jest.mock with a template literal',
      'jest.mock(`helpers/console_watcher`);',
      'helpers/console_watcher',
    ),
    invalid(
      'reports a dynamic import with a template literal',
      'const helpers = await import(`ee_jest/integration/helpers/test_helpers`);',
      'ee_jest/integration/helpers/test_helpers',
    ),
    invalid(
      'reports require with a template literal',
      'const waitForPromises = require(`jest/__helpers__/wait_for_promises`);',
      'jest/__helpers__/wait_for_promises',
    ),
    invalid(
      'reports a relative template literal into the integration helpers',
      'jest.mock(`../../helpers/test_helpers`);',
      '../../helpers/test_helpers',
    ),
    {
      name: 'runs without options and still reports aliases',
      code: "import { ignoreConsoleMessages } from 'helpers/console_watcher';",
      filename: SPEC_FILE,
      errors: [{ messageId: 'noMonolithTestHelper', data: { source: 'helpers/console_watcher' } }],
    },
  ],
});

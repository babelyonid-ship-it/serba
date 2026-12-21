import { PIPELINE_EXECUTION_POLICY_TYPE } from 'ee/security_orchestration/components/constants';
import { waitAndClick, waitForAssertion, waitForElement } from '../test_support/dom_helpers';
import { mountPolicyEditor } from '../test_setup';

// Spelled out rather than derived from the default template, which would make every
// assertion below true by construction.
const previewYaml = ({ strategy, skipCiAllowed }) => `pipeline_execution_policy:
  - name: ''
    description: ''
    enabled: true
    pipeline_config_strategy: ${strategy}
    content:
      include:
        - project: ''
    skip_ci:
      allowed: ${skipCiAllowed}
    variables_override:
      allowed: false
      exceptions: []
`;

const findPreview = () => document.querySelector('[data-testid="rule-editor-preview-content"]');
const findStrategyToggle = () =>
  document.querySelector('[data-testid="strategy-selector-dropdown"] button');
const findStrategyOption = (value) =>
  document.querySelector(
    `[data-testid="strategy-selector-dropdown"] [data-testid="listbox-item-${value}"]`,
  );
const findPreventSkipCiToggle = () =>
  document.querySelector('[data-testid="allow-selector"] button[role="switch"]');

describe('Pipeline execution policy rule mode', () => {
  setupBeforeEach(async () => {
    mountPolicyEditor({ policy: null, policyType: PIPELINE_EXECUTION_POLICY_TYPE });

    await waitForElement(findPreview);
  });

  it('writes the chosen strategy and the skip CI setting to the YAML', async () => {
    expect(findPreview().textContent).toBe(
      previewYaml({ strategy: 'inject_policy', skipCiAllowed: false }),
    );

    await waitAndClick(findStrategyToggle);
    await waitAndClick(() => findStrategyOption('override_project_ci'));

    await waitForAssertion(() => {
      expect(findPreview().textContent).toBe(
        previewYaml({ strategy: 'override_project_ci', skipCiAllowed: false }),
      );
    });

    expect(findPreventSkipCiToggle().getAttribute('aria-checked')).toBe('true');

    findPreventSkipCiToggle().click();

    await waitForAssertion(() => {
      expect(findPreview().textContent).toBe(
        previewYaml({ strategy: 'override_project_ci', skipCiAllowed: true }),
      );
    });
  });
});

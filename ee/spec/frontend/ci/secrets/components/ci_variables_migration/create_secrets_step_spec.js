import { GlAlert } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import ClipboardButton from '~/vue_shared/components/clipboard_button.vue';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import CreateSecretsStep from 'ee/ci/secrets/components/ci_variables_migration/create_secrets_step.vue';
import { mockRun, mockRunItem } from './mock_data';

describe('CreateSecretsStep', () => {
  let wrapper;

  const items = [
    mockRunItem({ id: 1, state: 'CREATED', variableKey: 'DEPLOY_PASSWORD' }),
    mockRunItem({ id: 2, state: 'CREATING', variableKey: 'API_KEY', secretName: 'API_KEY_2' }),
    mockRunItem({ id: 3, state: 'FAILED', variableKey: 'SIGNING_CERT', variableType: 'FILE' }),
  ];
  const run = mockRun({ waitingCount: 1, createdCount: 1, failedCount: 1, items });

  const createComponent = (props = {}) => {
    wrapper = mountExtended(CreateSecretsStep, {
      propsData: { run, canCreateSecret: true, ...props },
      directives: { GlTooltip: createMockDirective('gl-tooltip') },
    });
  };

  const findCard = () => wrapper.findComponent(CrudComponent);
  const findRows = () => wrapper.findAllByTestId('run-item-row');
  const findCellTexts = (row) => row.findAll('th, td').wrappers.map((cell) => cell.text());
  const findFailedBadge = () => wrapper.findByTestId('failed-badge');

  describe('with the run items', () => {
    beforeEach(() => {
      createComponent();
    });

    it('lists each secret with its status, and the creation date of created secrets', () => {
      expect(findCellTexts(findRows().at(0))).toEqual([
        expect.stringMatching(/^DEPLOY_PASSWORD\s+Copy YAML snippet$/),
        'Created',
        'Oct 13, 2026',
      ]);
      expect(findCellTexts(findRows().at(1))).toEqual(['API_KEY_2', 'Creation in progress', '']);
      expect(findCellTexts(findRows().at(2))).toEqual(['SIGNING_CERT', 'Failed', '']);
    });

    it('copies the job snippet of created secrets only', () => {
      const buttons = wrapper.findAllComponents(ClipboardButton);

      expect(buttons).toHaveLength(1);
      expect(buttons.at(0).props()).toMatchObject({
        text: expect.stringContaining('  DEPLOY_PASSWORD:\n'),
        title: 'Copy YAML snippet for DEPLOY_PASSWORD',
      });
    });

    it('explains a failure in a tooltip that keyboard users can reach', () => {
      expect(findFailedBadge().element.tagName).toBe('BUTTON');
      expect(getBinding(findFailedBadge().element, 'gl-tooltip')).toBeDefined();
      expect(findFailedBadge().attributes('title')).toBe(
        'Secret creation failed. Retry, and if it keeps failing, create the secret manually.',
      );
    });

    it('hides Retry while the run creates secrets', () => {
      expect(wrapper.findByTestId('retry-button').exists()).toBe(false);
    });

    it('says that leaving the page does not stop the import', () => {
      expect(findCard().props()).toMatchObject({
        title: 'Creating secrets',
        description:
          'Check the progress below. Leaving this page will not interrupt secret creation.',
      });
    });
  });

  it.each`
    counts                                                     | summary
    ${{ waitingCount: 3, createdCount: 1, failedCount: 0 }}    | ${'1 of 4 created'}
    ${{ waitingCount: 0, createdCount: 3, failedCount: 1 }}    | ${'3 of 4 created, 1 failed'}
    ${{ waitingCount: 0, createdCount: 1000, failedCount: 0 }} | ${'1,000 of 1,000 created'}
  `('summarizes the progress as "$summary"', ({ counts, summary }) => {
    createComponent({ run: { ...run, ...counts } });

    expect(wrapper.findByTestId('run-summary').text()).toBe(summary);
  });

  it('says a finished run has finished, without the progress description', () => {
    createComponent({ run: { ...run, state: 'FINISHED' } });

    expect(findCard().props()).toMatchObject({
      title: 'Finished creating secrets from your CI/CD variables',
      description: '',
    });
  });

  it('explains an interrupted run', () => {
    createComponent({ run: { ...run, state: 'INTERRUPTED' } });

    expect(findCard().props()).toMatchObject({
      title: 'Stopped creating secrets from your CI/CD variables',
      description:
        'Secret creation has stopped. The secrets already created are stored in GitLab Secrets Manager. To create the rest, import the variables again.',
    });
    expect(findCellTexts(findRows().at(1))).toEqual(['API_KEY_2', 'Not created', '']);
  });

  it('shows a loading card until the items load', () => {
    createComponent({ run: mockRun() });

    expect(findCard().props('isLoading')).toBe(true);
    expect(findRows()).toHaveLength(0);
  });

  describe('when the run fails to load', () => {
    describe('before its items load', () => {
      beforeEach(() => {
        createComponent({ run: null, hasError: true });
      });

      it('shows an alert instead of the card', () => {
        expect(wrapper.findComponent(GlAlert).text()).toBe(
          'Could not load the import progress. Reload the page to try again.',
        );
        expect(findCard().exists()).toBe(false);
      });
    });

    describe('after its items loaded', () => {
      beforeEach(() => {
        createComponent({ hasError: true });
      });

      it('keeps the items it already has', () => {
        expect(wrapper.findComponent(GlAlert).exists()).toBe(true);
        expect(findRows()).toHaveLength(3);
      });
    });
  });

  describe('when the run has stopped', () => {
    const createStoppedComponent = (props) =>
      createComponent({ run: { ...run, state: 'FINISHED' }, ...props });

    it('emits Retry for a failed secret', async () => {
      createStoppedComponent();

      await wrapper.findByTestId('retry-button').trigger('click');

      expect(wrapper.findByTestId('retry-button').attributes('aria-label')).toBe(
        'Retry SIGNING_CERT',
      );
      expect(wrapper.emitted('retry')).toEqual([[items[2]]]);
    });

    it.each`
      failureReason         | tooltip
      ${'SECRET_EXISTS'}    | ${'A secret with this name already exists. Delete that secret, then retry, or create the secret manually with another name.'}
      ${'VARIABLE_CHANGED'} | ${'The variable or the protected branch of the secret was deleted or changed after you selected it. If the variable still exists, undo the change, then retry, or import the variable again.'}
    `(
      'offers Retry, and names the fix, for a $failureReason failure',
      ({ failureReason, tooltip }) => {
        const item = mockRunItem({ id: 3, state: 'FAILED', variableKey: 'TAKEN', failureReason });
        createComponent({ run: mockRun({ state: 'FINISHED', failedCount: 1, items: [item] }) });

        expect(wrapper.findByTestId('retry-button').exists()).toBe(true);
        expect(findFailedBadge().attributes('title')).toBe(tooltip);
      },
    );

    it('hides Retry while a retry starts', () => {
      createStoppedComponent({ isRetrying: true });

      expect(wrapper.findByTestId('retry-button').exists()).toBe(false);
    });

    it.each`
      canCreateSecret | shows
      ${true}         | ${true}
      ${false}        | ${false}
      ${undefined}    | ${false}
    `(
      'shows Retry only to a user who can create secrets ($canCreateSecret)',
      ({ canCreateSecret, shows }) => {
        createStoppedComponent({ canCreateSecret });

        expect(wrapper.findByTestId('retry-button').exists()).toBe(shows);
      },
    );
  });
});

import { GlFormCheckbox } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import SelectVariablesStep from 'ee/ci/secrets/components/ci_variables_migration/select_variables_step.vue';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import { sortMigrationCandidates } from 'ee/ci/secrets/utils';
import { mockCandidate, mockCandidates } from './mock_data';

describe('SelectVariablesStep', () => {
  let wrapper;

  const candidates = sortMigrationCandidates(mockCandidates);
  const allIds = candidates.map(({ variable }) => variable.id);

  const createComponent = ({
    items = candidates,
    selectedIds = allIds,
    count = items.length,
    remainingSecrets = null,
    isLoading = false,
    isScanning = false,
    isScanFailed = false,
  } = {}) => {
    wrapper = mountExtended(SelectVariablesStep, {
      propsData: {
        candidates: items,
        count,
        selectedIds,
        remainingSecrets,
        isLoading,
        isScanning,
        isScanFailed,
      },
    });
  };

  const findCard = () => wrapper.findComponent(CrudComponent);
  const findRows = () => wrapper.findAllByTestId('candidate-row');
  const findRowCheckbox = (index) => findRows().at(index).findComponent(GlFormCheckbox);
  const findLimitAlert = () => wrapper.findByTestId('selection-limit-alert');
  const findSelectAll = () =>
    wrapper.findByRole('checkbox', { name: 'Select all potential secrets' });
  const rowTexts = () =>
    findRows().wrappers.map((row) =>
      row
        .findAll('th, td')
        .wrappers.slice(1)
        .map((cell) => cell.text().replace(/\s+/g, ' ')),
    );

  it('describes how many variables look like secrets', () => {
    createComponent({ count: 1500 });

    expect(findCard().props()).toMatchObject({
      title: 'Select potential secrets',
      description: '1,500 of your project variables look like they could be secrets.',
    });
  });

  it('lists each variable with its reason, environment and branches', () => {
    createComponent();

    expect(rowTexts()).toEqual([
      ['API_KEY The value is masked', 'All (default)', 'All (default)'],
      ['API_KEY The value is masked', 'staging', 'All (default)'],
      ['DEPLOY_PASSWORD Protected and masked', 'production', 'Protected only'],
      ['SIGNING_CERT The value is hidden', 'All (default)', 'All (default)'],
    ]);
  });

  it.each`
    kinds                                  | isProtected | reason
    ${['SECRET_DETECTION_RULE']}           | ${false}    | ${'The value looks like a secret'}
    ${['SECRET_DETECTION_RULE']}           | ${true}     | ${'Protected, and the value looks like a secret'}
    ${['SECRET_DETECTION_RULE', 'MASKED']} | ${false}    | ${'The value is masked'}
    ${['SECRET_DETECTION_RULE', 'HIDDEN']} | ${true}     | ${'Protected and hidden'}
    ${['UNKNOWN']}                         | ${false}    | ${''}
  `('describes $kinds (protected: $isProtected) as "$reason"', ({ kinds, isProtected, reason }) => {
    const candidate = mockCandidate({ id: 1, key: 'TOKEN', kinds, isProtected });
    createComponent({ items: [candidate], selectedIds: [] });

    expect(rowTexts()[0][0]).toBe(`TOKEN ${reason}`.trim());
  });

  describe('when there are no potential secrets', () => {
    beforeEach(() => {
      createComponent({ items: [], selectedIds: [] });
    });

    it('says none were found', () => {
      expect(wrapper.findByTestId('crud-empty').text()).toBe('No potential secrets found.');
      expect(findRows()).toHaveLength(0);
    });
  });

  it('shows a loading card that says what it waits for, without the list, count or limit', () => {
    createComponent({ isLoading: true, remainingSecrets: 0 });

    expect(findCard().props()).toMatchObject({
      isLoading: true,
      description: 'Checking your CI/CD variables for potential secrets. This can take a minute.',
    });
    expect(findRows()).toHaveLength(0);
    expect(wrapper.findByTestId('selected-count').exists()).toBe(false);
    expect(findLimitAlert().exists()).toBe(false);
  });

  it('announces the list once it loads', async () => {
    createComponent({ isLoading: true, count: 120 });

    expect(wrapper.findByTestId('loaded-status').text()).toBe('');

    await wrapper.setProps({ isLoading: false });

    expect(wrapper.findByTestId('loaded-status').text()).toBe(
      '120 of your project variables look like they could be secrets.',
    );
  });

  describe('when the list shows before the scan ends', () => {
    const stillChecking =
      'The check for secrets in variable values has not finished, so some variables might be missing from this list.';

    describe('with potential secrets', () => {
      beforeEach(() => {
        createComponent({ isScanning: true });
      });

      it('says some variables might be missing', () => {
        expect(wrapper.findByTestId('scan-status').text()).toBe(stillChecking);
        expect(wrapper.findByTestId('loaded-status').text()).toContain(stillChecking);
      });
    });

    describe('with no potential secrets found yet', () => {
      beforeEach(() => {
        createComponent({ items: [], selectedIds: [], isScanning: true });
      });

      it('says so in the empty state', () => {
        expect(wrapper.findByTestId('crud-empty').text()).toBe(
          `No potential secrets found. ${stillChecking}`,
        );
      });
    });
  });

  describe('when the scan failed', () => {
    const scanFailed =
      'The check for secrets in variable values failed, so some variables might be missing from this list.';

    describe('with potential secrets', () => {
      beforeEach(() => {
        createComponent({ isScanFailed: true });
      });

      it('says some variables might be missing', () => {
        expect(wrapper.findByTestId('scan-status').text()).toBe(scanFailed);
        expect(wrapper.findByTestId('loaded-status').text()).toContain(scanFailed);
      });
    });

    describe('with no potential secrets', () => {
      beforeEach(() => {
        createComponent({ items: [], selectedIds: [], isScanFailed: true });
      });

      it('says so in the empty state', () => {
        expect(wrapper.findByTestId('crud-empty').text()).toBe(
          `No potential secrets found. ${scanFailed}`,
        );
      });
    });
  });

  it('does not show the scan status once the scan ends', () => {
    createComponent();

    expect(wrapper.findByTestId('scan-status').exists()).toBe(false);
  });

  it('labels each checkbox with the key and environment', () => {
    createComponent();

    expect(
      wrapper.findByRole('checkbox', { name: 'Select variable API_KEY, staging' }).exists(),
    ).toBe(true);
  });

  describe('with some variables selected', () => {
    beforeEach(() => {
      createComponent({ selectedIds: [allIds[0], allIds[2]] });
    });

    it('counts the selection', () => {
      expect(wrapper.findByTestId('selected-count').text()).toBe('2 out of 4 selected');
    });

    it('shows the select-all checkbox as indeterminate', () => {
      expect(findSelectAll().element.indeterminate).toBe(true);
    });

    it('clears the selection from the select-all checkbox', async () => {
      await findSelectAll().setChecked(false);

      expect(wrapper.emitted('select')).toEqual([[[]]]);
    });

    describe("when a variable's checkbox is checked", () => {
      beforeEach(async () => {
        await findRowCheckbox(1).find('input').setChecked(true);
      });

      it('adds the variable', () => {
        expect(wrapper.emitted('select')).toEqual([[[allIds[0], allIds[2], allIds[1]]]]);
      });
    });

    it('keeps the rows out of the tab order', () => {
      expect(findRows().wrappers.map((row) => row.attributes('tabindex'))).toEqual(
        candidates.map(() => undefined),
      );
    });
  });

  describe('when the project can store fewer secrets than there are variables', () => {
    beforeEach(() => {
      createComponent({ remainingSecrets: 3, selectedIds: allIds.slice(0, 3) });
    });

    it('says how many it can store', () => {
      expect(findLimitAlert().text()).toBe(
        "This project can store up to 3 new secrets, so you can't select more variables to import.",
      );
    });

    it('disables the variables that are not selected', () => {
      expect(findRowCheckbox(3).props('disabled')).toBe(true);
      expect(findRowCheckbox(0).props('disabled')).toBe(false);
    });

    it('unchecks the select-all checkbox once a click on it clears the selection', async () => {
      const input = findSelectAll().element;
      input.checked = !input.checked;
      await findSelectAll().trigger('change');
      await waitForPromises();
      await wrapper.setProps({ selectedIds: wrapper.emitted('select')[0][0] });

      expect(findSelectAll().element.checked).toBe(false);
    });
  });

  describe('with nothing selected and room for 3', () => {
    beforeEach(() => {
      createComponent({ remainingSecrets: 3, selectedIds: [] });
    });

    it('selects up to the limit from the select-all checkbox', async () => {
      await findSelectAll().setChecked(true);

      expect(wrapper.emitted('select')).toEqual([[allIds.slice(0, 3)]]);
    });
  });

  it.each`
    remainingSecrets | count   | message
    ${0}             | ${4}    | ${"This project can't store more secrets, so you can't select variables to import."}
    ${1}             | ${4}    | ${"This project can store up to 1 new secret, so you can't select more variables to import."}
    ${4}             | ${4}    | ${null}
    ${null}          | ${4}    | ${null}
    ${null}          | ${1500} | ${'You can import up to 1,000 variables at a time, so only the newest 1,000 are listed.'}
    ${2000}          | ${1500} | ${'You can import up to 1,000 variables at a time, so only the newest 1,000 are listed.'}
  `(
    'shows "$message" with $remainingSecrets remaining secrets and $count variables',
    ({ remainingSecrets, count, message }) => {
      createComponent({ remainingSecrets, count, selectedIds: [] });

      expect(findLimitAlert().exists() && findLimitAlert().text()).toBe(message ?? false);
    },
  );

  it('selects every variable from the select-all checkbox', async () => {
    createComponent({ selectedIds: [] });

    await findSelectAll().setChecked(true);

    expect(wrapper.emitted('select')).toEqual([[allIds]]);
  });
});

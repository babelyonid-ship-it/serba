import { GlDisclosureDropdown, GlDisclosureDropdownItem, GlKeysetPagination } from '@gitlab/ui';
import { nextTick } from 'vue';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import SigningKeysCard from 'ee/packages_and_registries/artifact_registry/repositories/signing_keys/signing_keys_card.vue';
import { mockRpmSigningKey, mockRpmSigningKeysResponse } from '../../mock_data';

const rpmSigningKeys = (options) =>
  mockRpmSigningKeysResponse(options).data.organization.artifactCentral.rpmSigningKeys;

describe('ArtifactRegistrySigningKeysCard', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = mountExtended(SigningKeysCard, {
      propsData: {
        title: 'RPM',
        caption: 'RPM signing keys',
        emptyText: 'There are no RPM signing keys yet.',
        addText: 'Add RPM key',
        signingKeys: rpmSigningKeys(),
        ...props,
      },
      scopedSlots: {
        form: `<button data-testid="form-slot" @click="props.hideForm">Done</button>`,
      },
      attachTo: document.body,
    });
  };

  const findCrud = () => wrapper.findComponent(CrudComponent);
  const findNames = () => wrapper.findAllByTestId('signing-key-name');
  const findDefaultBadges = () => wrapper.findAllByTestId('signing-key-default-badge');
  const findAlgorithms = () => wrapper.findAllByTestId('signing-key-algorithm');
  const findFingerprints = () => wrapper.findAllByTestId('signing-key-fingerprint');
  const findFingerprintCopyButtons = () =>
    wrapper.findAllComponentsByTestId('signing-key-copy-fingerprint');
  const findPublicKeyCopyButtons = () =>
    wrapper.findAllComponentsByTestId('signing-key-copy-public-key');
  const findEmpty = () => wrapper.findByTestId('crud-empty');
  const findPagination = () => wrapper.findByTestId('crud-pagination');
  const findKeysetPagination = () => wrapper.findComponent(GlKeysetPagination);
  const findAddButton = () => wrapper.findByRole('button', { name: 'Add RPM key' });
  const findFormSlot = () => wrapper.findByTestId('form-slot');
  const findRows = () => wrapper.findAll('tbody tr');
  const findRowActions = (index) => findRows().at(index).findComponent(GlDisclosureDropdown);
  const findRowActionsToggle = (index) => findRowActions(index).find('button');
  const findRowActionItems = (index) =>
    findRowActions(index).findAllComponents(GlDisclosureDropdownItem);
  const findRowActionTexts = (index) =>
    findRowActionItems(index).wrappers.map((item) => item.text());
  const chooseRowAction = (index, text) =>
    findRowActionItems(index)
      .wrappers.find((item) => item.text() === text)
      .find('button')
      .trigger('click');
  const defaultKey = (overrides) => mockRpmSigningKey(overrides);
  const otherKey = (overrides) =>
    mockRpmSigningKey({
      id: '01937b2e-0000-7000-8000-000000000902',
      name: 'legacy-key',
      default: false,
      ...overrides,
    });

  it('passes its title and loading state to the card', () => {
    createComponent({ isLoading: true });

    expect(findCrud().props()).toMatchObject({ title: 'RPM', titleTag: 'h3', isLoading: true });
  });

  describe('when there are signing keys', () => {
    beforeEach(() => {
      createComponent();
    });

    it('stacks the rows in a narrow container', () => {
      expect(wrapper.find('table').classes()).toContain('b-table-stacked-sm');
    });

    it('captions the table for screen readers', () => {
      expect(wrapper.find('caption').text()).toBe('RPM signing keys');
      expect(wrapper.find('table').classes()).toContain('[&>caption]:gl-sr-only');
    });

    it('marks each key name as its row header', () => {
      expect(
        wrapper.findAll('tbody tr').wrappers.map((row) => row.find('th[scope="row"]').text()),
      ).toEqual([expect.stringContaining('release-key'), expect.stringContaining('legacy-key')]);
    });

    it('renders a row per key', () => {
      expect(findNames().wrappers.map((name) => name.text())).toEqual([
        'release-key',
        'legacy-key',
      ]);
    });

    it('badges the default key only', () => {
      expect(findDefaultBadges()).toHaveLength(1);
      expect(findDefaultBadges().at(0).text()).toBe('Default');
      expect(findDefaultBadges().at(0).element.closest('tr').textContent).toContain('release-key');
    });

    it('labels the algorithms for people', () => {
      expect(findAlgorithms().wrappers.map((algorithm) => algorithm.text())).toEqual([
        'RSA 4096',
        'RSA 3072',
      ]);
    });

    it('renders the fingerprints in a monospace font', () => {
      expect(findFingerprints().at(0).text()).toBe('0123456789ABCDEF0123456789ABCDEF01234567');
      expect(findFingerprints().at(0).classes()).toContain('gl-font-monospace');
    });

    it('copies each fingerprint', () => {
      expect(findFingerprintCopyButtons().wrappers.map((button) => button.props())).toEqual([
        expect.objectContaining({
          text: '0123456789ABCDEF0123456789ABCDEF01234567',
          title: 'Copy fingerprint of release-key',
        }),
        expect.objectContaining({
          text: 'FEDCBA9876543210FEDCBA9876543210FEDCBA98',
          title: 'Copy fingerprint of legacy-key',
        }),
      ]);
    });

    it('copies each public key from the actions column', () => {
      expect(findPublicKeyCopyButtons().wrappers.map((button) => button.props())).toEqual([
        expect.objectContaining({
          text: '-----BEGIN PGP PUBLIC KEY BLOCK-----\n\nmQINBGrelease\n-----END PGP PUBLIC KEY BLOCK-----\n',
          title: 'Copy public key of release-key',
        }),
        expect.objectContaining({
          text: '-----BEGIN PGP PUBLIC KEY BLOCK-----\n\nmQINBGlegacy\n-----END PGP PUBLIC KEY BLOCK-----\n',
          title: 'Copy public key of legacy-key',
        }),
      ]);
      expect(wrapper.findAll('thead th').at(3).text()).toBe('Actions');
      expect(wrapper.findAll('thead th').at(3).classes()).toContain('gl-text-right');
      expect(findPublicKeyCopyButtons().at(0).element.closest('td').cellIndex).toBe(3);
    });

    it('does not show the empty state', () => {
      expect(findEmpty().exists()).toBe(false);
    });
  });

  // publicKey is under @gl_introduced, so a backend without the field returns null.
  describe('when a key has no public key', () => {
    beforeEach(() => {
      createComponent({
        signingKeys: rpmSigningKeys({
          nodes: [
            mockRpmSigningKey({ publicKey: 'public-key' }),
            mockRpmSigningKey({ id: 'no-public-key', name: 'legacy-key', publicKey: null }),
          ],
        }),
      });
    });

    it('hides its public key copy button', () => {
      expect(findNames()).toHaveLength(2);
      expect(findPublicKeyCopyButtons().wrappers.map((button) => button.props('text'))).toEqual([
        'public-key',
      ]);
    });
  });

  describe('the pagination', () => {
    it('is hidden on a single page', () => {
      createComponent();

      expect(findPagination().exists()).toBe(false);
      expect(findKeysetPagination().exists()).toBe(false);
    });

    describe.each`
      hasNextPage | hasPreviousPage
      ${true}     | ${false}
      ${false}    | ${true}
      ${true}     | ${true}
    `(
      'when hasNextPage is $hasNextPage and hasPreviousPage is $hasPreviousPage',
      ({ hasNextPage, hasPreviousPage }) => {
        beforeEach(() => {
          createComponent({ signingKeys: rpmSigningKeys({ hasNextPage, hasPreviousPage }) });
        });

        it('is shown with the page info', () => {
          expect(findPagination().exists()).toBe(true);
          expect(findKeysetPagination().props()).toMatchObject({
            hasNextPage,
            hasPreviousPage,
            startCursor: 'start-cursor',
            endCursor: 'end-cursor',
            disabled: false,
          });
        });
      },
    );

    it('is disabled while a page loads', () => {
      createComponent({
        signingKeys: rpmSigningKeys({ hasNextPage: true }),
        paginationDisabled: true,
      });

      expect(findKeysetPagination().props('disabled')).toBe(true);
    });

    it.each(['prev', 'next'])('re-emits %s with the cursor', (event) => {
      createComponent({
        signingKeys: rpmSigningKeys({ hasNextPage: true, hasPreviousPage: true }),
      });

      findKeysetPagination().vm.$emit(event, 'cursor');

      expect(wrapper.emitted(event)).toEqual([['cursor']]);
    });
  });

  describe('when there are no keys', () => {
    beforeEach(() => {
      createComponent({ signingKeys: rpmSigningKeys({ nodes: [] }) });
    });

    it('shows the empty text', () => {
      expect(findEmpty().text()).toBe('There are no RPM signing keys yet.');
      expect(findNames()).toHaveLength(0);
    });
  });

  describe('the Add key action', () => {
    it('is hidden by default', () => {
      createComponent();

      expect(findAddButton().exists()).toBe(false);
    });

    describe('when the viewer can add keys', () => {
      beforeEach(() => {
        createComponent({ canAdd: true });
      });

      it('is shown as the card toggle', () => {
        expect(findAddButton().text()).toBe('Add RPM key');
        expect(findFormSlot().exists()).toBe(false);
      });

      it('opens the form in place of the button', async () => {
        await findAddButton().trigger('click');

        expect(findFormSlot().exists()).toBe(true);
        expect(findAddButton().exists()).toBe(false);
      });

      describe('when the form hides', () => {
        beforeEach(async () => {
          await findAddButton().trigger('click');
          await findFormSlot().trigger('click');
          await nextTick();
        });

        it('returns focus to the button', () => {
          expect(findFormSlot().exists()).toBe(false);
          expect(document.activeElement).toBe(findAddButton().element);
        });
      });
    });

    describe('when asked to start with the form', () => {
      describe('when the viewer can add keys', () => {
        beforeEach(async () => {
          createComponent({ canAdd: true, startWithForm: true });
          await nextTick();
        });

        it('opens the form on mount', () => {
          expect(findFormSlot().exists()).toBe(true);
          expect(findAddButton().exists()).toBe(false);
        });
      });

      describe('when the viewer cannot add keys', () => {
        beforeEach(async () => {
          createComponent({ startWithForm: true });
          await nextTick();
        });

        it('opens no form', () => {
          expect(findFormSlot().exists()).toBe(false);
        });
      });
    });
  });

  describe('the row actions', () => {
    describe('when the viewer can neither add nor delete keys', () => {
      beforeEach(() => {
        createComponent();
      });

      it('are hidden, leaving only the public key copy buttons', () => {
        expect(wrapper.findAllComponents(GlDisclosureDropdown)).toHaveLength(0);
        expect(findPublicKeyCopyButtons()).toHaveLength(2);
      });
    });

    describe('when the viewer can add and delete keys', () => {
      beforeEach(() => {
        createComponent({ canAdd: true, canDelete: true });
      });

      it('get their own column', () => {
        expect(wrapper.find('thead').text()).toContain('Actions');
      });

      it('are absent on the default key', () => {
        expect(findRowActions(0).exists()).toBe(false);
      });

      it('are a menu named after the key', () => {
        expect(wrapper.findByRole('button', { name: 'More actions for legacy-key' }).exists()).toBe(
          true,
        );
        expect(findRowActions(1).props()).toMatchObject({
          icon: 'ellipsis_v',
          textSrOnly: true,
          category: 'tertiary',
          noCaret: true,
          placement: 'bottom-end',
        });
      });

      it('offer Set as default and Delete on another key', () => {
        expect(findRowActionTexts(1)).toEqual(['Set as default', 'Delete']);
        expect(findRowActionItems(1).at(1).classes()).toContain('gl-new-dropdown-item-danger');
      });

      it('emits set-default with the key', async () => {
        await chooseRowAction(1, 'Set as default');

        expect(wrapper.emitted('set-default')).toEqual([
          [expect.objectContaining({ name: 'legacy-key' })],
        ]);
      });

      it("emits delete-key with the key, its row, and its menu's toggle", async () => {
        await chooseRowAction(1, 'Delete');

        const toggleId = findRowActionsToggle(1).attributes('id');
        expect(toggleId).toMatch(/^signing-key-actions-\d+-1$/);
        expect(wrapper.emitted('delete-key')).toEqual([
          [
            {
              key: expect.objectContaining({ name: 'legacy-key' }),
              index: 1,
              trigger: `#${toggleId}`,
            },
          ],
        ]);
      });
    });

    describe('when the viewer can add but not delete keys', () => {
      beforeEach(() => {
        createComponent({ canAdd: true });
      });

      it('offer only Set as default on another key', () => {
        expect(findRowActionTexts(1)).toEqual(['Set as default']);
      });
    });

    describe('when the viewer can delete but not add keys', () => {
      beforeEach(() => {
        createComponent({ canDelete: true });
      });

      it('offer only Delete on another key', () => {
        expect(findRowActionTexts(1)).toEqual(['Delete']);
      });

      it('hide the Add key action', () => {
        expect(findAddButton().exists()).toBe(false);
      });
    });

    describe('while a default is being set', () => {
      const findSetDefaultItem = () => findRowActionItems(1).at(0);

      beforeEach(() => {
        createComponent({ canAdd: true, canDelete: true, settingDefault: true });
      });

      it('disables Set as default', () => {
        expect(findSetDefaultItem().text()).toBe('Set as default');
        expect(findSetDefaultItem().attributes('aria-disabled')).toBe('true');
      });

      it('emits no set-default on click', async () => {
        await findSetDefaultItem().find('button').trigger('click');

        expect(wrapper.emitted('set-default')).toBeUndefined();
      });

      it('emits no set-default on Enter', async () => {
        await findSetDefaultItem().trigger('keydown', { code: 'Enter' });

        expect(wrapper.emitted('set-default')).toBeUndefined();
      });

      it('leaves Delete enabled', () => {
        expect(findRowActionItems(1).at(1).attributes('aria-disabled')).toBeUndefined();
      });
    });

    describe('on the only key', () => {
      it('offer Delete on the default key', () => {
        createComponent({
          canAdd: true,
          canDelete: true,
          signingKeys: rpmSigningKeys({ nodes: [defaultKey()] }),
        });

        expect(findRowActionTexts(0)).toEqual(['Delete']);
      });

      describe.each`
        hasNextPage | hasPreviousPage
        ${true}     | ${false}
        ${false}    | ${true}
      `(
        'when hasNextPage is $hasNextPage and hasPreviousPage is $hasPreviousPage',
        ({ hasNextPage, hasPreviousPage }) => {
          it('are absent on the default key', () => {
            createComponent({
              canAdd: true,
              canDelete: true,
              signingKeys: rpmSigningKeys({ nodes: [defaultKey()], hasNextPage, hasPreviousPage }),
            });

            expect(findRowActions(0).exists()).toBe(false);
          });
        },
      );
    });

    describe.each`
      count   | text
      ${1}    | ${'Used by 1 repository'}
      ${3}    | ${'Used by 3 repositories'}
      ${1200} | ${'Used by 1,200 repositories'}
    `('when $count repositories use a key', ({ count, text }) => {
      describe('and it is not the default', () => {
        beforeEach(() => {
          createComponent({
            canAdd: true,
            canDelete: true,
            signingKeys: rpmSigningKeys({
              nodes: [defaultKey(), otherKey({ repositoriesCount: count })],
            }),
          });
        });

        it(`says "${text}" under its name`, () => {
          expect(findRows().at(1).find('[data-testid="signing-key-used-by"]').text()).toBe(text);
        });

        it('offers only Set as default', () => {
          expect(findRowActionTexts(1)).toEqual(['Set as default']);
        });
      });

      describe('and it is the only key, the default', () => {
        beforeEach(() => {
          createComponent({
            canAdd: true,
            canDelete: true,
            signingKeys: rpmSigningKeys({ nodes: [defaultKey({ repositoriesCount: count })] }),
          });
        });

        it(`says "${text}" under its name`, () => {
          expect(findRows().at(0).find('[data-testid="signing-key-used-by"]').text()).toBe(text);
        });

        it('offers no actions', () => {
          expect(findRowActions(0).exists()).toBe(false);
        });
      });
    });

    describe('when no repository uses a key', () => {
      beforeEach(() => {
        createComponent({ canAdd: true });
      });

      it('says nothing about repositories under its name', () => {
        expect(wrapper.findAllByTestId('signing-key-used-by')).toHaveLength(0);
      });
    });
  });
});

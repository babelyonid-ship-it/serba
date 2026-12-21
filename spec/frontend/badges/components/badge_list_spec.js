import { GlTable, GlButton, GlPagination } from '@gitlab/ui';
import Vue from 'vue';
import { createTestingPinia } from '@pinia/testing';
import { PiniaVuePlugin } from 'pinia';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { GROUP_BADGE, PROJECT_BADGE } from '~/badges/constants';
import { useBadgeSettings } from '~/badges/store';
import BadgeList from '~/badges/components/badge_list.vue';
import Badge from '~/badges/components/badge.vue';
import { createDummyBadge } from '../dummy_badge';
import { MOCK_PAGINATION } from '../mock_data';

Vue.use(PiniaVuePlugin);

const numberOfDummyBadges = 3;
const badges = Array.from({ length: numberOfDummyBadges }).map((_, idx) => ({
  ...createDummyBadge(),
  id: idx,
}));

describe('BadgeList component', () => {
  let wrapper;
  let pinia;
  let store;

  const findTable = () => wrapper.findComponent(GlTable);
  const findTableRow = (pos) => findTable().find('tbody').findAll('tr').at(pos);
  const findButtons = () => wrapper.findByTestId('badge-actions').findAllComponents(GlButton);
  const findEditButton = () => wrapper.findByTestId('edit-badge-button');
  const findDeleteButton = () => wrapper.findByTestId('delete-badge');
  const findBadge = () => wrapper.findComponent(Badge);
  const findPagination = () => wrapper.findComponent(GlPagination);

  const createComponent = (customState) => {
    pinia = createTestingPinia();
    // store is created before the component is rendered
    store = useBadgeSettings();
    store.$patch({ isLoading: false, ...customState });

    wrapper = mountExtended(BadgeList, {
      global: { plugins: [pinia] },
      stubs: {
        GlTable,
        GlButton,
      },
    });
  };

  describe('for project badges', () => {
    it('renders a row for each badge', () => {
      createComponent({
        kind: PROJECT_BADGE,
        badges,
      });

      const rows = findTable().find('tbody').findAll('tr');

      expect(rows).toHaveLength(numberOfDummyBadges);
    });

    it('renders a message if no badges exist', () => {
      createComponent({
        kind: PROJECT_BADGE,
        badges: [],
      });

      expect(wrapper.text()).toMatch('This project has no badges');
    });

    describe('when loading', () => {
      beforeEach(() => {
        createComponent({ isLoading: true });
      });

      it('shows a loading icon', () => {
        const loadingIcon = wrapper.find('.gl-spinner');

        expect(loadingIcon.isVisible()).toBe(true);
      });
    });
  });

  describe('for group badges', () => {
    it('renders a row for each badge', () => {
      createComponent({
        kind: GROUP_BADGE,
        badges,
      });

      const rows = findTable().find('tbody').findAll('tr');

      expect(rows).toHaveLength(numberOfDummyBadges);
    });

    it('renders a message if no badges exist', () => {
      createComponent({
        kind: GROUP_BADGE,
        badges: [],
      });

      expect(wrapper.text()).toMatch('This group has no badges');
    });
  });

  describe('BadgeList item', () => {
    beforeEach(() => {
      createComponent({
        kind: PROJECT_BADGE,
        badges,
      });
    });

    it('renders the badge', () => {
      expect(findBadge().props('imageUrl')).toBe(badges[0].renderedImageUrl);
    });

    it('renders the badge name', () => {
      const badgeCell = findTableRow(0).findAll('td').at(0);

      expect(badgeCell.text()).toMatch(badges[0].name);
    });

    it('renders the badge link', () => {
      expect(wrapper.text()).toMatch(badges[0].linkUrl);
    });

    it('renders the badge kind', () => {
      expect(wrapper.text()).toMatch('Project Badge');
    });

    it('shows edit and delete buttons', () => {
      expect(findButtons()).toHaveLength(2);

      const editButton = findEditButton();

      expect(editButton.isVisible()).toBe(true);
      expect(editButton.element).toHaveSpriteIcon('pencil');

      const deleteButton = findDeleteButton();

      expect(deleteButton.isVisible()).toBe(true);
      expect(deleteButton.element).toHaveSpriteIcon('remove');
    });

    describe('when clicking the edit button', () => {
      beforeEach(() => {
        findEditButton().trigger('click');
      });

      it('calls editBadge', () => {
        expect(store.editBadge).toHaveBeenCalledWith(badges[0]);
      });
    });

    describe('when clicking the delete button', () => {
      beforeEach(() => {
        findDeleteButton().trigger('click');
      });

      it('calls updateBadgeInModal and shows modal', () => {
        expect(store.updateBadgeInModal).toHaveBeenCalledWith(badges[0]);
      });
    });
  });

  describe('Pagination', () => {
    describe.each`
      isLoading | nextPage | previousPage | expected
      ${true}   | ${2}     | ${null}      | ${false}
      ${true}   | ${null}  | ${1}         | ${false}
      ${true}   | ${null}  | ${null}      | ${false}
      ${false}  | ${2}     | ${null}      | ${true}
      ${false}  | ${null}  | ${1}         | ${true}
      ${false}  | ${null}  | ${null}      | ${false}
    `(
      'when isLoading is $isLoading, nextPage is $nextPage, and previousPage is $previousPage',
      ({ isLoading, nextPage, previousPage, expected }) => {
        beforeEach(() => {
          createComponent({
            isLoading,
            pagination: {
              ...MOCK_PAGINATION,
              nextPage,
              previousPage,
            },
          });
        });

        it(`does${expected ? '' : ' not'} render pagination`, () => {
          expect(findPagination().exists()).toBe(expected);
        });
      },
    );

    describe('events', () => {
      beforeEach(() => {
        createComponent({
          pagination: MOCK_PAGINATION,
        });
      });

      describe('when @input is emitted with valid page', () => {
        beforeEach(() => {
          findPagination().vm.$emit('input', MOCK_PAGINATION.nextPage);
        });

        it('calls actions.loadBadges with the correct page', () => {
          expect(store.loadBadges).toHaveBeenCalledWith({
            page: MOCK_PAGINATION.nextPage,
          });
        });
      });

      describe('when user tries to navigate before page 1', () => {
        beforeEach(() => {
          findPagination().vm.$emit('input', 0);
        });

        it('does not call actions.loadBadges', () => {
          expect(store.loadBadges).not.toHaveBeenCalled();
        });
      });

      describe('when user tries to navigate past the last page', () => {
        beforeEach(() => {
          findPagination().vm.$emit('input', MOCK_PAGINATION.totalPages + 1);
        });

        it('does not call actions.loadBadges', () => {
          expect(store.loadBadges).not.toHaveBeenCalled();
        });
      });
    });
  });
});

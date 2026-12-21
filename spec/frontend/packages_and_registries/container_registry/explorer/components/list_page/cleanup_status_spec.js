import { GlIcon, GlLink, GlPopover, GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { helpPagePath } from '~/helpers/help_page_helper';
import CleanupStatus from '~/packages_and_registries/container_registry/explorer/components/list_page/cleanup_status.vue';
import {
  CLEANUP_STATUS_SCHEDULED,
  CLEANUP_STATUS_ONGOING,
  CLEANUP_STATUS_UNFINISHED,
  UNFINISHED_STATUS,
  UNSCHEDULED_STATUS,
  SCHEDULED_STATUS,
  ONGOING_STATUS,
} from '~/packages_and_registries/container_registry/explorer/constants';

describe('cleanup_status', () => {
  let wrapper;

  const findMainIcon = () => wrapper.findByTestId('main-icon');
  const findMainIconName = () => wrapper.findByTestId('main-icon').findComponent(GlIcon);
  const findExtraInfoIcon = () => wrapper.findByTestId('extra-info');
  const findPopover = () => wrapper.findComponent(GlPopover);

  const cleanupPolicyHelpPage = helpPagePath(
    'user/packages/container_registry/reduce_container_registry_storage.html',
    { anchor: 'how-the-cleanup-policy-works' },
  );

  const mountComponent = (propsData = { status: SCHEDULED_STATUS }) => {
    wrapper = shallowMountExtended(CleanupStatus, {
      propsData,
      stubs: {
        GlLink,
        GlPopover,
        GlSprintf,
      },
    });
  };

  describe.each`
    status                | visible  | text
    ${UNFINISHED_STATUS}  | ${true}  | ${CLEANUP_STATUS_UNFINISHED}
    ${SCHEDULED_STATUS}   | ${true}  | ${CLEANUP_STATUS_SCHEDULED}
    ${ONGOING_STATUS}     | ${true}  | ${CLEANUP_STATUS_ONGOING}
    ${UNSCHEDULED_STATUS} | ${false} | ${''}
  `('when the status is $status', ({ status, visible, text }) => {
    beforeEach(() => {
      mountComponent({ status });
    });

    it(`has the main icon visibility ${visible} and the correct text`, () => {
      expect(findMainIcon().exists()).toBe(visible);
      expect(wrapper.text()).toContain(text);
    });
  });

  describe('main icon', () => {
    it('exists', () => {
      mountComponent();

      expect(findMainIcon().exists()).toBe(true);
    });

    describe.each`
      status                | visible  | iconName
      ${UNFINISHED_STATUS}  | ${true}  | ${'expire'}
      ${SCHEDULED_STATUS}   | ${true}  | ${'clock'}
      ${ONGOING_STATUS}     | ${true}  | ${'clock'}
      ${UNSCHEDULED_STATUS} | ${false} | ${''}
    `('with the status "$status"', ({ status, visible, iconName }) => {
      beforeEach(() => {
        mountComponent({ status });
      });

      it(`matches "${iconName}"`, () => {
        expect(findMainIcon().exists()).toBe(visible);
        if (visible) {
          const actualIcon = findMainIconName();
          expect(actualIcon.exists()).toBe(true);
          expect(actualIcon.props('name')).toBe(iconName);
        }
      });
    });
  });

  describe('extra info icon', () => {
    describe.each`
      status               | visible
      ${UNFINISHED_STATUS} | ${true}
      ${SCHEDULED_STATUS}  | ${false}
      ${ONGOING_STATUS}    | ${false}
    `('when the status is $status', ({ status, visible }) => {
      beforeEach(() => {
        mountComponent({ status, expirationPolicy: { next_run_at: '2063-04-08T01:44:03Z' } });
      });

      it(`has the extra icon visibility ${visible}`, () => {
        expect(findExtraInfoIcon().exists()).toBe(visible);
      });
    });

    describe('when the status is unfinished and expirationPolicy does not exist', () => {
      beforeEach(() => {
        mountComponent({
          status: UNFINISHED_STATUS,
        });
      });

      it('does not show the extra icon', () => {
        expect(findExtraInfoIcon().exists()).toBe(false);
      });
    });

    describe('with an unfinished status and an expirationPolicy', () => {
      beforeEach(() => {
        jest
          .spyOn(Date, 'now')
          .mockImplementation(() => new Date('2063-04-04T00:42:00Z').getTime());

        mountComponent({
          status: UNFINISHED_STATUS,
          expirationPolicy: { next_run_at: '2063-04-08T01:44:03Z' },
        });
      });

      it(`has a popover with a learn more link and a time frame for the next run`, () => {
        expect(findPopover().exists()).toBe(true);
        expect(findPopover().text()).toContain(
          'The cleanup will continue within 4 days. Learn more',
        );
        expect(findPopover().findComponent(GlLink).exists()).toBe(true);
        expect(findPopover().findComponent(GlLink).attributes('href')).toBe(cleanupPolicyHelpPage);
      });

      it('has an id that matches the popover target attribute', () => {
        const id = findExtraInfoIcon().attributes('id');

        expect(id).toMatch(/status-info-[0-9]+/);
        expect(findPopover().props('target')).toEqual(id);
      });
    });
  });
});

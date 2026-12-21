import { GlBadge } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import ImportStatusBadge from '~/import/offline_transfer/import/history/components/import_status_badge.vue';

describe('OfflineTransferImportStatusBadge', () => {
  let wrapper;

  const findBadge = () => wrapper.findComponent(GlBadge);

  const createComponent = ({ props = {} } = {}) => {
    wrapper = shallowMountExtended(ImportStatusBadge, {
      propsData: { status: 'created', ...props },
    });
  };

  describe.each`
    status        | text           | variant
    ${'created'}  | ${'Pending'}   | ${'neutral'}
    ${'finished'} | ${'Complete'}  | ${'success'}
    ${'failed'}   | ${'Failed'}    | ${'danger'}
    ${'timeout'}  | ${'Timeout'}   | ${'danger'}
    ${'canceled'} | ${'Cancelled'} | ${'neutral'}
  `('when the status is $status', ({ status, text, variant }) => {
    beforeEach(() => {
      createComponent({ props: { status } });
    });

    it(`renders the "${text}" badge`, () => {
      expect(findBadge().text()).toBe(text);
      expect(findBadge().props('variant')).toBe(variant);
    });
  });

  describe('when the import is in progress', () => {
    beforeEach(() => {
      createComponent({ props: { status: 'started' } });
    });

    it('uses import wording', () => {
      expect(findBadge().text()).toBe('Importing…');
      expect(findBadge().props('variant')).toBe('info');
    });
  });

  describe('when a finished import had failures', () => {
    beforeEach(() => {
      createComponent({ props: { status: 'finished', hasFailures: true } });
    });

    it('renders the partially completed badge', () => {
      expect(findBadge().text()).toBe('Partially completed');
      expect(findBadge().props('variant')).toBe('warning');
    });
  });

  describe('when an unfinished import has failures', () => {
    beforeEach(() => {
      createComponent({ props: { status: 'failed', hasFailures: true } });
    });

    it('does not render the partially completed badge', () => {
      expect(findBadge().text()).toBe('Failed');
      expect(findBadge().props('variant')).toBe('danger');
    });
  });

  describe('when the status is not recognised', () => {
    beforeEach(() => {
      createComponent({ props: { status: 'something_unexpected' } });
    });

    it('renders nothing', () => {
      expect(findBadge().exists()).toBe(false);
    });
  });
});

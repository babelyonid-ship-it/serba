import { GlAvatar, GlSprintf, GlLink, GlSkeletonLoader } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import component from '~/vue_shared/components/registry/title_area.vue';

describe('title area', () => {
  let wrapper;

  const findSubHeaderSlot = () => wrapper.findByTestId('sub-header');
  const findRightActionsSlot = () => wrapper.findByTestId('right-actions');
  const findMetadataSlot = (name) => wrapper.findByTestId(name);
  const findTitle = () => wrapper.findByTestId('page-heading');
  const findAvatar = () => wrapper.findComponent(GlAvatar);
  const findInfoMessages = () => wrapper.findAllByTestId('info-message');
  const findSkeletonLoader = () => wrapper.findComponent(GlSkeletonLoader);

  const mountComponent = ({ propsData = { title: 'foo' }, slots } = {}) => {
    wrapper = shallowMountExtended(component, {
      propsData,
      stubs: { GlSprintf, PageHeading },
      slots: {
        'sub-header': '<div data-testid="sub-header" />',
        'right-actions': '<div data-testid="right-actions" />',
        ...slots,
      },
    });
  };

  const generateSlotMocks = (names) =>
    names.reduce((acc, current) => {
      acc[current] = `<div data-testid="${current}" />`;
      return acc;
    }, {});

  describe('title', () => {
    it('if slot is not present defaults to prop', () => {
      mountComponent();

      expect(findTitle().text()).toBe('foo');
    });

    it('if slot is present uses slot', () => {
      mountComponent({
        slots: {
          title: 'slot_title',
        },
      });
      expect(findTitle().text()).toBe('slot_title');
    });
  });

  describe('avatar', () => {
    it('is shown if avatar props exist', () => {
      mountComponent({ propsData: { title: 'foo', avatar: 'baz' } });

      expect(findAvatar().props('src')).toBe('baz');
    });

    it('is hidden if avatar props does not exist', () => {
      mountComponent();

      expect(findAvatar().exists()).toBe(false);
    });
  });

  describe.each`
    slotName           | finderFunction
    ${'sub-header'}    | ${findSubHeaderSlot}
    ${'right-actions'} | ${findRightActionsSlot}
  `('$slotName slot', ({ finderFunction, slotName }) => {
    describe('when the slot is filled', () => {
      beforeEach(() => {
        mountComponent();
      });

      it('renders the slot', () => {
        expect(finderFunction().exists()).toBe(true);
      });
    });

    describe('when the slot is empty', () => {
      beforeEach(() => {
        mountComponent({ slots: { [slotName]: '' } });
      });

      it('does not render the slot', () => {
        expect(finderFunction().exists()).toBe(false);
      });
    });
  });

  describe.each`
    slotNames
    ${['metadata-foo']}
    ${['metadata-foo', 'metadata-bar']}
    ${['metadata-foo', 'metadata-bar', 'metadata-baz']}
  `('$slotNames metadata slots', ({ slotNames }) => {
    const slots = generateSlotMocks(slotNames);

    describe('when the slot is present', () => {
      beforeEach(() => {
        mountComponent({ slots });
      });

      it('renders the metadata slots', () => {
        slotNames.forEach((name) => {
          expect(findMetadataSlot(name).exists()).toBe(true);
        });
      });
    });

    describe('when metadata-loading is true', () => {
      beforeEach(() => {
        mountComponent({ slots, propsData: { title: 'foo', metadataLoading: true } });
      });

      it('does not render the metadata slots', () => {
        slotNames.forEach((name) => {
          expect(findMetadataSlot(name).exists()).toBe(false);
        });
      });
    });
  });

  describe('metadata skeleton loader', () => {
    const slots = generateSlotMocks(['metadata-foo']);

    describe('when metadata loading is false', () => {
      beforeEach(() => {
        mountComponent({ slots });
      });

      it('does not render the skeleton loader', () => {
        expect(findSkeletonLoader().exists()).toBe(false);
      });
    });

    describe('when metadata loading is true', () => {
      beforeEach(() => {
        mountComponent({ propsData: { metadataLoading: true }, slots });
      });

      it('renders the skeleton loader', () => {
        expect(findSkeletonLoader().exists()).toBe(true);
      });
    });
  });

  describe('info-messages', () => {
    describe('when infoMessages contains a message', () => {
      beforeEach(() => {
        mountComponent({ propsData: { infoMessages: [{ text: 'foo foo bar bar' }] } });
      });

      it('shows a message', () => {
        const messages = findInfoMessages();
        expect(messages).toHaveLength(1);
        expect(messages.at(0).text()).toBe('foo foo bar bar');
      });
    });

    describe('when infoMessages contains a message with a link', () => {
      beforeEach(() => {
        mountComponent({
          propsData: {
            infoMessages: [{ text: 'foo %{docLinkStart}link%{docLinkEnd}', link: 'bar' }],
          },
        });
      });

      it('shows a link', () => {
        const message = findInfoMessages().at(0);

        expect(message.findComponent(GlLink).attributes('href')).toBe('bar');
        expect(message.text()).toBe('foo link');
      });
    });

    it('multiple messages generates multiple spans', () => {
      mountComponent({ propsData: { infoMessages: [{ text: 'foo' }, { text: 'bar' }] } });

      expect(findInfoMessages()).toHaveLength(2);
    });
  });
});

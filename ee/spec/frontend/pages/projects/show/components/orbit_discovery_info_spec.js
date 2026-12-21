import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import OrbitDiscoveryCard from 'ee/orbit/components/discovery/orbit_discovery_card.vue';
import OrbitDiscoveryInfo from 'ee/pages/projects/show/components/orbit_discovery_info.vue';

describe('OrbitDiscoveryInfo', () => {
  let wrapper;
  let dismiss;

  const experimentContext = { experiment: 'orbit_discovery_card', variant: 'candidate' };

  const OfferStub = {
    props: ['groupPath', 'page'],
    render() {
      return this.$scopedSlots.default({ dismiss, experimentContext });
    },
  };

  const findCard = () => wrapper.findComponent(OrbitDiscoveryCard);

  beforeEach(() => {
    dismiss = jest.fn();

    wrapper = shallowMountExtended(OrbitDiscoveryInfo, {
      propsData: { groupPath: 'fernbrook', settingsPath: '/groups/fernbrook/-/settings/orbit' },
      stubs: { OrbitDiscoveryOffer: OfferStub },
    });
  });

  it('asks the server about the group and the page', () => {
    expect(wrapper.findComponent(OfferStub).props()).toEqual({
      groupPath: 'fernbrook',
      page: 'project_overview',
    });
  });

  it('renders the card with the settings path and the experiment context', () => {
    expect(findCard().props()).toEqual({
      text: 'View connections between projects',
      setUpPath: '/groups/fernbrook/-/settings/orbit',
      page: 'project_overview',
      experimentContext,
    });
  });

  describe('when the card is dismissed', () => {
    beforeEach(() => {
      findCard().vm.$emit('dismiss');
    });

    it('dismisses the offer', () => {
      expect(dismiss).toHaveBeenCalled();
    });
  });
});

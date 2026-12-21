import { shallowMount } from '@vue/test-utils';
import Alerts from 'ee/vue_shared/dashboards/components/alerts.vue';

describe('alerts component', () => {
  let wrapper;

  const mount = (propsData = {}) =>
    shallowMount(Alerts, {
      propsData,
    });

  describe('when multiple alerts are present', () => {
    beforeEach(() => {
      wrapper = mount({
        count: 2,
      });
    });

    it('renders multiple alert count', () => {
      expect(wrapper.element.querySelector('.js-alert-count').innerText.trim()).toBe('2 Alerts');
    });
  });

  describe('when there is one alert', () => {
    beforeEach(() => {
      wrapper = mount({
        count: 1,
      });
    });

    it('renders count for one alert', () => {
      expect(wrapper.element.querySelector('.js-alert-count').innerText.trim()).toBe('1 Alert');
    });
  });

  describe('wrapped components', () => {
    describe('icon', () => {
      it('renders warning', () => {
        wrapper = mount({
          count: 1,
        });

        expect(wrapper.element.querySelector('.js-dashboard-alerts-icon')).not.toBe(null);
      });
    });
  });
});

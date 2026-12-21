import initProductUsageData from '~/pages/admin/application_settings/metrics_and_profiling/product_usage_data';
import { ELEMENT_IDS } from '~/pages/admin/application_settings/metrics_and_profiling/constants';

describe('Product Usage Data', () => {
  let snowplowCheckbox;
  let productUsageCheckbox;
  let snowplowSettings;

  beforeEach(() => {
    document.body.innerHTML = `
      <input type="checkbox" id="${ELEMENT_IDS.PRODUCT_USAGE_DATA}" />
      <input type="checkbox" id="${ELEMENT_IDS.SNOWPLOW_ENABLED}" />
      <div id="js-snowplow-settings" style="display: none;"></div>
    `;

    snowplowCheckbox = document.getElementById(ELEMENT_IDS.SNOWPLOW_ENABLED);
    productUsageCheckbox = document.getElementById(ELEMENT_IDS.PRODUCT_USAGE_DATA);
    snowplowSettings = document.getElementById('js-snowplow-settings');
  });

  describe('initProductUsageData Functionality', () => {
    describe('when snowplow is not checked', () => {
      beforeEach(() => {
        initProductUsageData();
      });

      it('should hide snowplow settings', () => {
        expect(snowplowSettings.style.display).toBe('none');
      });
    });

    describe('when snowplow is checked', () => {
      beforeEach(() => {
        snowplowCheckbox.checked = true;

        initProductUsageData();
      });

      it('should show snowplow settings', () => {
        expect(snowplowSettings.style.display).toBe('block');
      });
    });

    describe('when product usage is checked', () => {
      beforeEach(() => {
        initProductUsageData();

        snowplowCheckbox.checked = true;
        productUsageCheckbox.checked = true;
        productUsageCheckbox.dispatchEvent(new Event('change'));
      });

      it('should uncheck snowplow', () => {
        expect(snowplowCheckbox.checked).toBe(false);
      });
    });

    it('should uncheck product usage after snowplow is checked', () => {
      initProductUsageData();

      productUsageCheckbox.checked = true;
      snowplowCheckbox.checked = true;
      snowplowCheckbox.dispatchEvent(new Event('change'));

      expect(productUsageCheckbox.checked).toBe(false);
    });

    describe('when snowplow checkbox changes to checked', () => {
      beforeEach(() => {
        initProductUsageData();

        snowplowCheckbox.checked = true;
        snowplowCheckbox.dispatchEvent(new Event('change'));
      });

      it('should toggle snowplow settings visibility', () => {
        expect(snowplowSettings.style.display).toBe('block');

        snowplowCheckbox.checked = false;
        snowplowCheckbox.dispatchEvent(new Event('change'));
        expect(snowplowSettings.style.display).toBe('none');
      });
    });
  });
});

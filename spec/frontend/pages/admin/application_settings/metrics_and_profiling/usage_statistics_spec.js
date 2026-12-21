import initSetHelperText, {
  setHelperText,
  checkOptionalMetrics,
  checkUsagePingGeneration,
  initUsagePingGenerationState,
} from '~/pages/admin/application_settings/metrics_and_profiling/usage_statistics';

describe('Optional Metrics Tests for EE', () => {
  beforeEach(() => {
    document.body.innerHTML = `
      <div id="service_ping_features_helper_text"></div>
      <label id="service_ping_features_label" class=""></label>
      <input type="checkbox" id="application_setting_usage_ping_features_enabled" />
      <input type="checkbox" id="application_setting_usage_ping_enabled" />
      <input type="checkbox" id="application_setting_usage_ping_generation_enabled" />
      <input type="checkbox" id="application_setting_include_optional_metrics_in_service_ping" />
    `;
  });

  describe('setHelperText Functionality', () => {
    describe('when optional metrics are enabled', () => {
      beforeEach(() => {
        const optionalMetricsServicePingCheckbox = document.getElementById(
          'application_setting_include_optional_metrics_in_service_ping',
        );
        optionalMetricsServicePingCheckbox.checked = true;
        setHelperText(optionalMetricsServicePingCheckbox);
      });

      it('should enable helper text', () => {
        const helperText = document.getElementById('service_ping_features_helper_text').textContent;
        expect(helperText).toBe(
          'You can enable Registration Features because optional data in Service Ping is enabled.',
        );
      });
    });

    describe('when optional metrics are disabled', () => {
      beforeEach(() => {
        const optionalMetricsServicePingCheckbox = document.getElementById(
          'application_setting_include_optional_metrics_in_service_ping',
        );
        optionalMetricsServicePingCheckbox.checked = false;
        setHelperText(optionalMetricsServicePingCheckbox);
      });

      it('should disable helper text', () => {
        const helperText = document.getElementById('service_ping_features_helper_text').textContent;
        expect(helperText).toBe(
          'To enable Registration Features, first enable optional data in Service Ping.',
        );
      });
    });
  });

  describe('checkOptionalMetrics Functionality', () => {
    let optionalMetricsCheckbox;
    let servicePingCheckbox;
    let generationCheckbox;

    beforeEach(() => {
      servicePingCheckbox = document.getElementById('application_setting_usage_ping_enabled');
      generationCheckbox = document.getElementById(
        'application_setting_usage_ping_generation_enabled',
      );
      optionalMetricsCheckbox = document.getElementById(
        'application_setting_include_optional_metrics_in_service_ping',
      );
    });

    describe('when service ping is disabled', () => {
      beforeEach(() => {
        servicePingCheckbox.checked = false;
        checkOptionalMetrics(servicePingCheckbox);
      });

      it('should disable optional metrics', () => {
        expect(optionalMetricsCheckbox.disabled).toBe(true);
        expect(optionalMetricsCheckbox.checked).toBe(false);
      });
    });

    describe('when generation is enabled but service ping is disabled', () => {
      beforeEach(() => {
        servicePingCheckbox.checked = false;
        generationCheckbox.checked = true;
        checkOptionalMetrics(servicePingCheckbox);
      });

      it('should enable optional metrics', () => {
        expect(optionalMetricsCheckbox.disabled).toBe(false);
      });
    });

    describe('when service ping is enabled', () => {
      beforeEach(() => {
        servicePingCheckbox.checked = true;
        generationCheckbox.checked = false;
        checkOptionalMetrics(servicePingCheckbox);
      });

      it('should enable optional metrics', () => {
        expect(optionalMetricsCheckbox.disabled).toBe(false);
      });
    });

    describe('when both service ping and generation are disabled', () => {
      beforeEach(() => {
        servicePingCheckbox.checked = false;
        generationCheckbox.checked = false;
        checkOptionalMetrics(servicePingCheckbox);
      });

      it('should disable optional metrics', () => {
        expect(optionalMetricsCheckbox.disabled).toBe(true);
        expect(optionalMetricsCheckbox.checked).toBe(false);
      });
    });
  });

  describe('Features checkbox state', () => {
    let optionalMetricsServicePingCheckbox;

    describe('when the optional metrics checkbox is checked', () => {
      beforeEach(() => {
        initSetHelperText();

        optionalMetricsServicePingCheckbox = document.getElementById(
          'application_setting_include_optional_metrics_in_service_ping',
        );
        optionalMetricsServicePingCheckbox.checked = true;
        optionalMetricsServicePingCheckbox.dispatchEvent(new Event('change'));
      });

      it('should enable/disable features checkbox', () => {
        const servicePingFeaturesCheckbox = document.getElementById(
          'application_setting_usage_ping_features_enabled',
        );

        expect(servicePingFeaturesCheckbox.disabled).toBe(false);

        optionalMetricsServicePingCheckbox.checked = false;
        optionalMetricsServicePingCheckbox.dispatchEvent(new Event('change'));

        expect(servicePingFeaturesCheckbox.disabled).toBe(true);
      });
    });
  });
});

describe('Without Optional Metrics Checkbox for CE', () => {
  beforeEach(() => {
    document.body.innerHTML = `
      <div id="service_ping_features_helper_text"></div>
      <label id="service_ping_features_label" class=""></label>
      <input type="checkbox" id="application_setting_usage_ping_features_enabled" />
      <input type="checkbox" id="application_setting_usage_ping_enabled" />
      <input type="checkbox" id="application_setting_usage_ping_generation_enabled" />
    `;
  });

  describe('initSetHelperText Functionality Without Optional Metrics Checkbox for CE', () => {
    describe('when the service ping checkbox is checked', () => {
      let servicePingCheckbox;

      beforeEach(() => {
        initSetHelperText();

        servicePingCheckbox = document.getElementById('application_setting_usage_ping_enabled');
        servicePingCheckbox.checked = true;
        servicePingCheckbox.dispatchEvent(new Event('change'));
      });

      it('should set helper text for service ping', () => {
        let helperText = document.getElementById('service_ping_features_helper_text').textContent;
        expect(helperText).toBe(
          'You can enable Registration Features because Service Ping is enabled.',
        );

        servicePingCheckbox.checked = false;
        servicePingCheckbox.dispatchEvent(new Event('change'));

        helperText = document.getElementById('service_ping_features_helper_text').textContent;
        expect(helperText).toBe('To enable Registration Features, first enable Service Ping.');
      });

      it('should enable/disable features checkbox', () => {
        const servicePingFeaturesCheckbox = document.getElementById(
          'application_setting_usage_ping_features_enabled',
        );

        expect(servicePingFeaturesCheckbox.disabled).toBe(false);

        servicePingCheckbox.checked = false;
        servicePingCheckbox.dispatchEvent(new Event('change'));

        expect(servicePingFeaturesCheckbox.disabled).toBe(true);
      });
    });
  });
});

describe('Usage Ping Generation Functionality', () => {
  beforeEach(() => {
    document.body.innerHTML = `
      <input type="checkbox" id="application_setting_usage_ping_enabled" />
      <input type="checkbox" id="application_setting_usage_ping_generation_enabled" />
    `;
  });

  afterEach(() => {
    document.body.innerHTML = '';
  });

  describe('checkUsagePingGeneration', () => {
    let servicePingCheckbox;
    let generationCheckbox;

    beforeEach(() => {
      servicePingCheckbox = document.getElementById('application_setting_usage_ping_enabled');
      generationCheckbox = document.getElementById(
        'application_setting_usage_ping_generation_enabled',
      );
    });

    describe('when service ping is enabled', () => {
      beforeEach(() => {
        servicePingCheckbox.checked = true;
        checkUsagePingGeneration(servicePingCheckbox);
      });

      it('should check and disable generation checkbox', () => {
        expect(generationCheckbox.checked).toBe(true);
        expect(generationCheckbox.disabled).toBe(true);
      });
    });

    describe('when service ping is disabled', () => {
      beforeEach(() => {
        generationCheckbox.checked = false;
        servicePingCheckbox.checked = false;
        checkUsagePingGeneration(servicePingCheckbox);
      });

      it('should enable generation checkbox', () => {
        expect(generationCheckbox.disabled).toBe(false);
        expect(generationCheckbox.checked).toBe(false); // original state
      });
    });

    it('should handle missing generation checkbox gracefully', () => {
      document.body.innerHTML = `
        <input type="checkbox" id="application_setting_usage_ping_enabled" />
      `;

      servicePingCheckbox = document.getElementById('application_setting_usage_ping_enabled');
      servicePingCheckbox.checked = true;

      expect(() => checkUsagePingGeneration(servicePingCheckbox)).not.toThrow();
    });
  });

  describe('initUsagePingGenerationState', () => {
    it('should initialize generation checkbox state based on service ping checkbox', () => {
      const servicePingCheckbox = document.getElementById('application_setting_usage_ping_enabled');
      const generationCheckbox = document.getElementById(
        'application_setting_usage_ping_generation_enabled',
      );

      servicePingCheckbox.checked = true;
      generationCheckbox.checked = false;
      initUsagePingGenerationState();

      expect(generationCheckbox.checked).toBe(false); // server-side value
      expect(generationCheckbox.disabled).toBe(true);
    });

    it('should respond to service ping checkbox changes', () => {
      const servicePingCheckbox = document.getElementById('application_setting_usage_ping_enabled');
      const generationCheckbox = document.getElementById(
        'application_setting_usage_ping_generation_enabled',
      );

      initUsagePingGenerationState();

      servicePingCheckbox.checked = true;
      servicePingCheckbox.dispatchEvent(new Event('change'));

      expect(generationCheckbox.checked).toBe(true);
      expect(generationCheckbox.disabled).toBe(true);

      servicePingCheckbox.checked = false;
      servicePingCheckbox.dispatchEvent(new Event('change'));

      expect(generationCheckbox.disabled).toBe(false);
    });

    describe('when the generation checkbox is unchecked', () => {
      let generationCheckbox;
      let optionalMetricsCheckbox;

      beforeEach(() => {
        document.body.innerHTML = `
        <input type="checkbox" id="application_setting_usage_ping_enabled" />
        <input type="checkbox" id="application_setting_usage_ping_generation_enabled" checked />
        <input type="checkbox" id="application_setting_include_optional_metrics_in_service_ping" />
        <input type="checkbox" id="application_setting_usage_ping_features_enabled" />
      `;

        generationCheckbox = document.getElementById(
          'application_setting_usage_ping_generation_enabled',
        );
        optionalMetricsCheckbox = document.getElementById(
          'application_setting_include_optional_metrics_in_service_ping',
        );

        initUsagePingGenerationState();

        generationCheckbox.checked = false;
        generationCheckbox.dispatchEvent(new Event('change'));
      });

      it('disables and unchecks optional metrics', () => {
        expect(optionalMetricsCheckbox.disabled).toBe(true);
        expect(optionalMetricsCheckbox.checked).toBe(false);
      });

      describe('when the generation checkbox is checked again', () => {
        beforeEach(() => {
          generationCheckbox.checked = true;
          generationCheckbox.dispatchEvent(new Event('change'));
        });

        it('enables optional metrics while service ping is disabled', () => {
          expect(optionalMetricsCheckbox.disabled).toBe(false);
        });
      });
    });

    it('should handle missing checkboxes gracefully', () => {
      document.body.innerHTML = '';

      expect(() => initUsagePingGenerationState()).not.toThrow();
    });
  });
});

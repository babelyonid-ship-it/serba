import { setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import { screen } from 'ee_jest/integration/helpers/test_helpers';
import restSecurityConfiguration from './fixture_variants/rest_security_configuration';
import { mountProjectRegistry, waitForBodyText } from './test_setup';

const SCANNING_ON_TEXT = 'Container scanning for registry: On';

// The apollo provider caches the security configuration response for the lifetime of the module,
// so each scanning state needs its own spec file.
describe('Project container registry container scanning metadata when scanning is on', () => {
  setupBeforeEach(async () => {
    setQueryVariant(restSecurityConfiguration).enabled();
    mountProjectRegistry();
    await waitForBodyText(SCANNING_ON_TEXT);
  });

  it('shows the metadata as on', () => {
    expect(screen.queryByTestId('container-scanning-metadata').textContent).toContain(
      SCANNING_ON_TEXT,
    );
    expect(screen.queryByTestId('container-scanning-shield-icon').getAttribute('aria-label')).toBe(
      SCANNING_ON_TEXT,
    );
  });
});

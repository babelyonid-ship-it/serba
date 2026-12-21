import { screen, waitForAssertion } from 'ee_jest/integration/helpers/test_helpers';
import { mountProjectRegistry, waitForBodyText } from './test_setup';

const SCANNING_OFF_TEXT = 'Container scanning for registry: Off';
const POPOVER_TEXT =
  'Continuous container scanning runs in the registry when any image or database is updated.';

const findMetadata = () => screen.queryByTestId('container-scanning-metadata');
const findShieldIcon = () => screen.queryByTestId('container-scanning-shield-icon');
const findPopover = () => screen.queryByTestId('container-scanning-metadata-popover');

// The apollo provider caches the security configuration response for the lifetime of the module,
// so each scanning state needs its own spec file.
describe('Project container registry container scanning metadata when scanning is off', () => {
  setupBeforeEach(async () => {
    mountProjectRegistry();
    await waitForBodyText(SCANNING_OFF_TEXT);
  });

  it('shows the metadata as off', () => {
    expect(findMetadata().textContent).toContain(SCANNING_OFF_TEXT);
    expect(findShieldIcon().getAttribute('aria-label')).toBe(SCANNING_OFF_TEXT);
  });

  describe('when the shield icon is hovered', () => {
    beforeEach(() => {
      findShieldIcon().dispatchEvent(new MouseEvent('mouseenter', { bubbles: true }));
    });

    it('shows the popover', () =>
      waitForAssertion(() => {
        expect(findPopover().textContent).toContain(POPOVER_TEXT);
      }));
  });
});

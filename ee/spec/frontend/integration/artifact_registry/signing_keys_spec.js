import { waitFor } from '@testing-library/vue';
import { expectGraphQLCalls, snapshotRequests } from 'ee_jest/integration/core/operation_helpers';
import { setFeatureFlags, setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import {
  findButtonContainingText,
  findToastMessages,
  getText,
  screen,
  setInputValue,
  waitAndClick,
  waitForElement,
  waitForElementToBeNull,
  within,
} from 'ee_jest/integration/helpers/test_helpers';
import repositories from './fixture_variants/repositories';
import { mountArtifactRegistryApp } from './test_setup';

const findMoreActions = () => screen.queryByTestId('more-actions');
const findPanel = () => screen.queryByTestId('signing-keys-panel');
const withinPanel = (testId) => {
  const panel = findPanel();
  return panel ? within(panel).queryByTestId(testId) : null;
};
const RPM_CARD = 'signing-keys-card';
const DEBIAN_CARD = 'debian-signing-keys-card';
const withinCard = (cardTestId, testId) => {
  const card = withinPanel(cardTestId);
  return card ? within(card).queryByTestId(testId) : null;
};
const keyNames = (cardTestId = RPM_CARD) =>
  Array.from(
    withinPanel(cardTestId)?.querySelectorAll('[data-testid="signing-key-name"]') ?? [],
    getText,
  );
const defaultKeyNames = (cardTestId = RPM_CARD) =>
  Array.from(
    withinPanel(cardTestId)?.querySelectorAll('[data-testid="signing-key-default-badge"]') ?? [],
    (badge) => getText(badge.closest('tr').querySelector('[data-testid="signing-key-name"]')),
  );
const findRowActions = (name) => {
  const panel = findPanel();
  return panel ? findButtonContainingText(`More actions for ${name}`, panel) : null;
};
const chooseRowAction = async (name, action) => {
  const toggle = await waitAndClick(() => findRowActions(name));
  const menu = document.getElementById(toggle.getAttribute('aria-controls'));
  await waitAndClick(() => findButtonContainingText(action, menu));
};
const findShownModal = () => document.querySelector('.modal.show');
const findUsedByLines = () =>
  Array.from(
    withinPanel(RPM_CARD).querySelectorAll('[data-testid="signing-key-used-by"]'),
    (line) => [
      getText(line.closest('tr').querySelector('[data-testid="signing-key-name"]')),
      getText(line),
    ],
  );

const openSigningKeysPanel = async (
  mountOptions,
  flags = { artifactRegistryGoDebianRpm: true },
) => {
  const portal = document.createElement('div');
  portal.id = 'contextual-panel-portal';
  document.body.appendChild(portal);

  setFeatureFlags(flags);
  mountArtifactRegistryApp('/', mountOptions);

  await waitAndClick(() => findMoreActions()?.querySelector('button') ?? null);
  // GlDisclosureDropdownItem replaces the item's data-testid with its own.
  await waitAndClick(() => {
    const actions = findMoreActions();
    return actions ? findButtonContainingText('Signing keys', actions) : null;
  });
  await waitForElement(() => (keyNames().length ? findPanel() : null));
};

afterEach(() => {
  document.getElementById('contextual-panel-portal')?.remove();
});

describe('Artifact Registry RPM signing keys, for a viewer who cannot create repositories', () => {
  setupBeforeEach(async () => {
    await openSigningKeysPanel({ canCreateRepositories: false });
  });

  it('lists the keys and their use, read-only', () => {
    expect(keyNames()).toEqual(['release-key', 'legacy-key']);
    expect(findUsedByLines()).toEqual([['release-key', 'Used by 1 repository']]);
    expect(
      within(findPanel()).getByRole('button', { name: 'Copy public key of release-key' }).dataset
        .clipboardText,
    ).toBe('armored');
    expect(findRowActions('release-key')).toBeNull();
    expect(findRowActions('legacy-key')).toBeNull();
    expect(withinCard(RPM_CARD, 'crud-form-toggle')).toBeNull();
  });
});

describe('Artifact Registry RPM signing keys, opened from the empty state', () => {
  setupBeforeEach(async () => {
    setQueryVariant(repositories).empty();
    await openSigningKeysPanel();
  });

  it('lists the keys of the organization next to the empty state', () => {
    expect(screen.queryByText('No repositories yet')).not.toBeNull();
    expect(keyNames()).toEqual(['release-key', 'legacy-key']);
  });

  it('closes on Escape and gives focus back to the More actions toggle', async () => {
    document.dispatchEvent(new KeyboardEvent('keydown', { key: 'Escape' }));

    await waitForElementToBeNull(findPanel);
    expect(document.activeElement).toBe(findMoreActions().querySelector('button'));
  });
});

describe('Artifact Registry empty state, for a viewer who cannot create repositories', () => {
  setupBeforeEach(async () => {
    setQueryVariant(repositories).empty();
    setFeatureFlags({ artifactRegistryGoDebianRpm: true });
    mountArtifactRegistryApp('/', { canCreateRepositories: false });
    await waitForElement(() => screen.queryByText('No repositories found'));
  });

  it('offers no More actions menu', () => {
    expect(findMoreActions()).toBeNull();
  });
});

describe('Artifact Registry RPM signing keys', () => {
  setupBeforeEach(async () => {
    await openSigningKeysPanel();
  });

  it('lists the keys of the organization', () => {
    expect(keyNames()).toEqual(['release-key', 'legacy-key']);
    expect(defaultKeyNames()).toEqual(['release-key']);
  });

  it('says which keys repositories use', () => {
    expect(findUsedByLines()).toEqual([['release-key', 'Used by 1 repository']]);
  });

  it('offers no actions on a default key that a repository uses', () => {
    expect(findRowActions('release-key')).toBeNull();
    expect(findRowActions('legacy-key')).not.toBeNull();
  });

  it('adds a key, announces it, and lists it', async () => {
    const baseline = snapshotRequests();

    await waitAndClick(() => withinCard(RPM_CARD, 'crud-form-toggle'));
    setInputValue(
      await waitForElement(() => withinCard(RPM_CARD, 'signing-key-form-name')),
      'new-key',
    );
    await waitAndClick(() => withinCard(RPM_CARD, 'signing-key-form-submit'));

    await waitFor(() => {
      expect(findToastMessages()).toContain('RPM signing key new-key added.');
      expect(keyNames()).toEqual(['release-key', 'legacy-key', 'new-key']);
      expect(withinPanel('rpm-signing-key-form')).toBeNull();
      expectGraphQLCalls(baseline, {
        expect: ['createArtifactRegistryRpmSigningKey', 'getArtifactRegistryRpmSigningKeys'],
        forbid: ['getArtifactRegistryRepositories'],
      });
    });
  });

  it('sets a key as the default, announces it, and moves the badge', async () => {
    const baseline = snapshotRequests();

    await chooseRowAction('legacy-key', 'Set as default');

    await waitFor(() => {
      expect(findToastMessages()).toContain('RPM signing key legacy-key is now the default.');
      expect(defaultKeyNames()).toEqual(['legacy-key']);
      expectGraphQLCalls(baseline, {
        expect: ['setDefaultArtifactRegistryRpmSigningKey', 'getArtifactRegistryRpmSigningKeys'],
        forbid: ['getArtifactRegistryRepositories'],
      });
    });
  });

  it('deletes a key after confirmation, announces it, and lists the rest', async () => {
    const baseline = snapshotRequests();

    await chooseRowAction('legacy-key', 'Delete');
    const modal = await waitForElement(findShownModal);
    expect(getText(modal)).toContain(
      'Are you sure you want to delete the signing key legacy-key? This action cannot be undone.',
    );
    await waitAndClick(() => findButtonContainingText('Delete signing key', modal));

    await waitFor(() => {
      expect(findToastMessages()).toContain('RPM signing key legacy-key was deleted.');
      expect(keyNames()).toEqual(['release-key']);
      expect(findShownModal()).toBeNull();
      expectGraphQLCalls(baseline, {
        expect: ['deleteArtifactRegistryRpmSigningKey', 'getArtifactRegistryRpmSigningKeys'],
        forbid: ['getArtifactRegistryRepositories'],
      });
    });
  });
});

describe('Artifact Registry Debian signing keys', () => {
  setupBeforeEach(async () => {
    await openSigningKeysPanel();
  });

  it('lists the keys of the organization with their public key', async () => {
    await waitFor(() => expect(keyNames(DEBIAN_CARD)).toEqual(['apt-key', 'old-apt-key']));
    expect(defaultKeyNames(DEBIAN_CARD)).toEqual(['apt-key']);
    expect(
      within(withinPanel(DEBIAN_CARD)).getByRole('button', { name: 'Copy public key of apt-key' })
        .dataset.clipboardText,
    ).toBe('armored');
  });

  it('offers no actions on the default key while other keys exist', async () => {
    await waitFor(() => expect(keyNames(DEBIAN_CARD)).toEqual(['apt-key', 'old-apt-key']));
    expect(findRowActions('apt-key')).toBeNull();
    expect(findRowActions('old-apt-key')).not.toBeNull();
  });

  it('adds a key, announces it, and lists it', async () => {
    const baseline = snapshotRequests();

    await waitAndClick(() => withinCard(DEBIAN_CARD, 'crud-form-toggle'));
    setInputValue(
      await waitForElement(() => withinCard(DEBIAN_CARD, 'signing-key-form-name')),
      'new-apt-key',
    );
    await waitAndClick(() => withinCard(DEBIAN_CARD, 'signing-key-form-submit'));

    await waitFor(() => {
      expect(findToastMessages()).toContain('Debian signing key new-apt-key added.');
      expect(keyNames(DEBIAN_CARD)).toEqual(['apt-key', 'old-apt-key', 'new-apt-key']);
      expect(withinPanel('debian-signing-key-form')).toBeNull();
      expectGraphQLCalls(baseline, {
        expect: ['createArtifactRegistryDebianSigningKey', 'getArtifactRegistryDebianSigningKeys'],
        forbid: ['getArtifactRegistryRepositories', 'getArtifactRegistryRpmSigningKeys'],
      });
    });
  });

  it('sets a key as the default, announces it, and moves the badge', async () => {
    const baseline = snapshotRequests();

    await chooseRowAction('old-apt-key', 'Set as default');

    await waitFor(() => {
      expect(findToastMessages()).toContain('Debian signing key old-apt-key is now the default.');
      expect(defaultKeyNames(DEBIAN_CARD)).toEqual(['old-apt-key']);
      expectGraphQLCalls(baseline, {
        expect: [
          'setDefaultArtifactRegistryDebianSigningKey',
          'getArtifactRegistryDebianSigningKeys',
        ],
        forbid: ['getArtifactRegistryRepositories', 'getArtifactRegistryRpmSigningKeys'],
      });
    });
  });

  it('deletes a key after confirmation, announces it, and lists the rest', async () => {
    const baseline = snapshotRequests();

    await chooseRowAction('old-apt-key', 'Delete');
    const modal = await waitForElement(findShownModal);
    expect(getText(modal)).toContain(
      'Are you sure you want to delete the signing key old-apt-key? This action cannot be undone.',
    );
    await waitAndClick(() => findButtonContainingText('Delete signing key', modal));

    await waitFor(() => {
      expect(findToastMessages()).toContain('Debian signing key old-apt-key was deleted.');
      expect(keyNames(DEBIAN_CARD)).toEqual(['apt-key']);
      expect(findShownModal()).toBeNull();
      expectGraphQLCalls(baseline, {
        expect: ['deleteArtifactRegistryDebianSigningKey', 'getArtifactRegistryDebianSigningKeys'],
        forbid: ['getArtifactRegistryRepositories', 'getArtifactRegistryRpmSigningKeys'],
      });
    });
  });
});

import { waitFor } from '@testing-library/vue';
import MergeRequestStore from 'ee/vue_merge_request_widget/stores/mr_widget_store';
import initMrWidget from '~/vue_merge_request_widget';
import ceMockData, { MR_WIDGET_DATA_EXTRA_KEYS } from 'jest/vue_merge_request_widget/mock_data';
import eeMockData, {
  EE_MR_WIDGET_DATA_EXTRA_KEYS,
} from 'ee_jest/vue_merge_request_widget/mock_data';
import { activateVariant } from 'ee_jest/integration/helpers/setup_utils';
import { registerBootstrappedApp } from 'ee_jest/integration/helpers/test_helpers';
import {
  GRAPHQL_VARIANTS,
  RECORDINGS,
  REST_VARIANTS,
} from './fixture_variants/merge_request_widget';

// Records every key that the store reads from the data it gets.
jest.mock('ee/vue_merge_request_widget/stores/mr_widget_store', () => {
  const { default: Store } = jest.requireActual(
    'ee/vue_merge_request_widget/stores/mr_widget_store',
  );
  const reads = new Set();
  const copies = [];
  const track = (data) =>
    new Proxy(data, {
      get(target, key) {
        if (typeof key === 'string') reads.add(key);
        return target[key];
      },
      has(target, key) {
        if (typeof key === 'string') reads.add(key);
        return key in target;
      },
      // A copy of the data would hide the reads made on it.
      ownKeys(target) {
        copies.push(new Error().stack.split('\n')[2]?.trim());
        return Reflect.ownKeys(target);
      },
    });

  return class TrackedStore extends Store {
    static reads = reads;

    static copies = copies;

    static instances = 0;

    constructor(data) {
      super(track(data));
      TrackedStore.instances += 1;
    }

    setData(data, isRebased) {
      return super.setData(track(data), isRebased);
    }
  };
});

// Sent only under a condition that no recorded state meets: an entity `if:`, or a
// license or permission check around an EE page script.
const CONDITIONAL_KEYS = [
  'browser_performance',
  'license_scanning',
  'load_performance',
  'metrics_reports_path',
  'security_policies_path',
];

const STATES = Object.keys(RECORDINGS);
const bootedStates = [];
const recordedKeys = new Set();

const notSent = (keys) => {
  // Each check needs the keys from every state, so it fails when a filter or a random order
  // skipped a boot.
  expect(bootedStates).toEqual(STATES);

  return [...keys]
    .filter((key) => !recordedKeys.has(key) && !CONDITIONAL_KEYS.includes(key))
    .sort();
};

// Boots the widget as the merge request page does: the page scripts build
// `window.gl.mrWidgetData`, then the widget entry point mounts on it and loads the REST data.
async function bootWidget(state) {
  const recording = RECORDINGS[state];

  [...Object.values(REST_VARIANTS), ...Object.values(GRAPHQL_VARIANTS)]
    .filter((variants) => state in variants)
    .forEach(({ query }) => activateVariant(query, state));

  window.gl = {};
  // Rails sets these on every page. `index.js` copies them into the widget data.
  window.gon = {
    ...window.gon,
    gitlab_logo: '/assets/gitlab_logo.png',
    default_avatar_url: '/assets/no_avatar.png',
  };
  document.body.insertAdjacentHTML('beforeend', '<div id="js-vue-mr-widget"></div>');
  // eslint-disable-next-line no-new-func
  new Function(recording.pageScript)();

  const instances = MergeRequestStore.instances + 1;
  registerBootstrappedApp(initMrWidget());
  await waitFor(() => expect(MergeRequestStore.instances).toBe(instances));

  // A page script can create a key with no value, for example `a.b = a.b`.
  [window.gl.mrWidgetData, recording.widget, recording.cachedWidget].forEach((data) =>
    Object.entries(data)
      .filter(([, value]) => value !== undefined)
      .forEach(([key]) => recordedKeys.add(key)),
  );
  bootedStates.push(state);
}

describe('Merge request widget store contract', () => {
  it.each(STATES)('boots the widget in the %s state', async (state) => {
    await bootWidget(state);

    expect(MergeRequestStore.reads.size).toBeGreaterThan(0);
  });

  it('reads only keys that the server sends', () => {
    expect(notSent(MergeRequestStore.reads)).toEqual([]);
  });

  it('never copies its data', () => {
    expect(bootedStates).toEqual(STATES);
    expect(MergeRequestStore.copies).toEqual([]);
  });

  it('lists only conditional keys that the store reads', () => {
    expect(notSent([])).toEqual([]);
    expect(CONDITIONAL_KEYS.filter((key) => recordedKeys.has(key))).toEqual([]);
    expect(CONDITIONAL_KEYS.filter((key) => !MergeRequestStore.reads.has(key))).toEqual([]);
  });

  it.each([
    ['CE mock data', Object.keys(ceMockData)],
    ['EE mock data', Object.keys(eeMockData)],
    // Specs may add only these keys to the page data, through `checkMrWidgetData`.
    ['CE extra page data keys', MR_WIDGET_DATA_EXTRA_KEYS],
    ['EE extra page data keys', EE_MR_WIDGET_DATA_EXTRA_KEYS],
  ])('%s hold only keys that the server sends', (_, keys) => {
    expect(notSent(keys)).toEqual([]);
  });
});

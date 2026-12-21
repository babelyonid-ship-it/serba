import { GlIntersectionObserver } from '@gitlab/ui';
import { setupBeforeEach } from '@gitlab/frontend-tests/integration/setup-budget';
import designListSvg from 'test_fixtures/graphql/work_items/integration/get_work_item_design_list_features_svg.query.graphql.json';
import { waitForElement } from 'ee_jest/integration/helpers/test_helpers';
import {
  findIssueToEdit,
  findInDrawer,
  selectIssue,
} from 'ee_jest/integration/work_items/test_helpers';
import { setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import { getWorkItemDesignListFeatures } from 'ee_jest/integration/work_items/fixture_variants';
import {
  setupWorkItemsListApollo,
  createWorkItemsListRouter,
  setupWorkItemsDrawerHooks,
  mountWorkItemsListApp,
} from '../drawer_shared_test_helpers';

setupWorkItemsListApollo();

const [{ filename, image }] =
  designListSvg.data.workItem.features.designs.designCollection.designs.nodes;

describe('Work item designs with an SVG file', () => {
  const router = createWorkItemsListRouter();

  setupWorkItemsDrawerHooks();

  // The tile sets the image URL once it is in view, so wait on the property rather than the node.
  const findDesignImage = () => {
    const img = findInDrawer('design-image')?.querySelector('img.design-img');

    return img?.src ? img : null;
  };
  const findInlineSvg = () => findInDrawer('design-image')?.querySelector('svg') ?? null;

  // The tile only sets the image URL once it is in view, and jsdom never reports that.
  const originalIntersectionObserver = global.IntersectionObserver;

  beforeEach(() => {
    global.IntersectionObserver = jest.fn((callback) => {
      const observer = {
        observe: (target) => {
          queueMicrotask(() => {
            // The tile may have unmounted by the time the browser would report it.
            if (target.$_gl_intersectionHandler) {
              callback([{ target, isIntersecting: true }], observer);
            }
          });
        },
        unobserve: () => {},
        disconnect: () => {},
      };
      return observer;
    });
    GlIntersectionObserver.getObserver.cache.clear();
  });

  afterEach(() => {
    global.IntersectionObserver = originalIntersectionObserver;
    GlIntersectionObserver.getObserver.cache.clear();
  });

  setupBeforeEach(async () => {
    setQueryVariant(getWorkItemDesignListFeatures).svgDesign();

    mountWorkItemsListApp({ router });
    await waitForElement(findIssueToEdit);
    await selectIssue();
    await waitForElement(findDesignImage);
  });

  it('renders the SVG as an image, not inline #security', () => {
    expect(findDesignImage().getAttribute('alt')).toBe(filename);
    expect(findDesignImage().src).toBe(image);
    expect(findInlineSvg()).toBe(null);
    expect(findInDrawer('design-image').innerHTML).not.toContain('<script');
  });
});

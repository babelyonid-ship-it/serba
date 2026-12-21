import { mount } from '@vue/test-utils';
import { nextTick } from 'vue';
import { GREEN_BOX_IMAGE_URL, RED_BOX_IMAGE_URL } from 'spec/test_constants';
import ImageDiffViewer from '~/vue_shared/components/diff_viewer/viewers/image_diff_viewer.vue';
import ImageViewer from '~/vue_shared/components/content_viewer/viewers/image_viewer.vue';

describe('ImageDiffViewer component', () => {
  const requiredProps = {
    diffMode: 'replaced',
    newPath: GREEN_BOX_IMAGE_URL,
    oldPath: RED_BOX_IMAGE_URL,
  };
  const allProps = {
    ...requiredProps,
    oldSize: 2048,
    newSize: 1024,
  };
  let wrapper;

  const createComponent = (props, slots) => {
    wrapper = mount(ImageDiffViewer, { propsData: props, slots });
  };

  const findViewModeButtons = () => wrapper.findAll('[data-testid="image-view-mode"]');
  const findSelectedViewMode = () =>
    findViewModeButtons().wrappers.find((button) => button.attributes('aria-pressed') === 'true');
  const switchViewMode = (index) => findViewModeButtons().at(index).trigger('click');

  const triggerEvent = (eventName, el = wrapper.$el, clientX = 0) => {
    const event = new MouseEvent(eventName, {
      bubbles: true,
      cancelable: true,
      view: window,
      detail: 1,
      screenX: clientX,
      clientX,
    });

    // JSDOM does not implement experimental APIs
    event.pageX = clientX;

    el.dispatchEvent(event);
  };

  const dragSlider = (sliderElement, doc, dragPixel) => {
    triggerEvent('mousedown', sliderElement);
    triggerEvent('mousemove', doc.body, dragPixel);
    triggerEvent('mouseup', doc.body);
  };

  it('renders image diff for replaced', () => {
    createComponent(allProps);
    const metaInfoElements = wrapper.findAll('.image-info');

    expect(wrapper.find('.added img').element.src).toBe(GREEN_BOX_IMAGE_URL);
    expect(wrapper.find('.deleted img').element.src).toBe(RED_BOX_IMAGE_URL);
    expect(findViewModeButtons().wrappers.map((button) => button.text())).toEqual([
      '2-up',
      'Swipe',
      'Onion skin',
    ]);
    expect(findSelectedViewMode().text()).toBe('2-up');
    expect(metaInfoElements).toHaveLength(2);
    expect(metaInfoElements.at(0).text()).toBe('2.00 KiB');
    expect(metaInfoElements.at(1).text()).toBe('1.00 KiB');
  });

  it('renders unencoded image path', () => {
    createComponent({ ...allProps, encodePath: false });
    expect(wrapper.findComponent(ImageViewer).props('encodePath')).toBe(false);
  });

  it('renders image diff for new', () => {
    createComponent({ ...allProps, diffMode: 'new', oldPath: '' });

    expect(wrapper.find('.added img').element.src).toBe(GREEN_BOX_IMAGE_URL);
    expect(wrapper.find('.image-info').text()).toBe('1.00 KiB');
  });

  it('renders image diff for deleted', () => {
    createComponent({ ...allProps, diffMode: 'deleted', newPath: '' });

    expect(wrapper.find('.deleted img').element.src).toBe(RED_BOX_IMAGE_URL);
    expect(wrapper.find('.image-info').text()).toBe('2.00 KiB');
  });

  it('renders image diff for renamed', () => {
    createComponent(
      { ...allProps, diffMode: 'renamed' },
      { 'image-overlay': '<span class="overlay">test</span>' },
    );

    expect(wrapper.find('img').element.src).toBe(GREEN_BOX_IMAGE_URL);
    expect(wrapper.find('.overlay').exists()).toBe(true);
    expect(wrapper.find('.image-info').text()).toBe('2.00 KiB');
  });

  describe('swipeMode', () => {
    beforeEach(() => {
      createComponent(requiredProps);
    });

    it('switches to Swipe Mode', async () => {
      await switchViewMode(1);

      expect(findSelectedViewMode().text()).toBe('Swipe');
    });

    it('sizes the new image frame to cover the larger of both images', async () => {
      await switchViewMode(1);
      const [oldImage, newImage] = wrapper.find('.swipe').findAllComponents(ImageViewer).wrappers;

      oldImage.vm.$emit('img-loaded', { renderedWidth: 400, renderedHeight: 300 });
      newImage.vm.$emit('img-loaded', { renderedWidth: 240, renderedHeight: 120 });
      await nextTick();

      expect(wrapper.find('.swipe .frame.added').attributes('style')).toBe(
        'width: 402px; height: 302px;',
      );
    });
  });

  describe('onionSkin', () => {
    beforeEach(() => {
      createComponent({ ...requiredProps });
    });

    it('switches to Onion Skin Mode', async () => {
      await switchViewMode(2);

      expect(findSelectedViewMode().text()).toBe('Onion skin');
    });

    it('has working drag handler', async () => {
      await switchViewMode(2);

      dragSlider(wrapper.find('.dragger').element, document, 20);
      await nextTick();

      expect(wrapper.find('.dragger').attributes('style')).toBe('left: 20px;');
      expect(wrapper.find('.added.frame').attributes('style')).toBe('opacity: 0.2;');
    });
  });
});

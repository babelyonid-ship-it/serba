import { GlIcon } from '@gitlab/ui';
import { mount, shallowMount } from '@vue/test-utils';
import { nextTick } from 'vue';
import ImageLightbox from '~/behaviors/components/image_lightbox.vue';
import ClipboardButton from '~/vue_shared/components/clipboard_button.vue';

describe('ImageLightbox', () => {
  let wrapper;

  const defaultImages = [
    { imageSrc: 'https://example.com/image1.jpg', imageAlt: 'First image' },
    { imageSrc: 'https://example.com/image2.png', imageAlt: 'Second image' },
    { imageSrc: 'https://example.com/image3.gif', imageAlt: 'Third image' },
  ];

  const createComponent = (props = {}, mountFn = shallowMount) => {
    wrapper = mountFn(ImageLightbox, {
      propsData: {
        images: defaultImages,
        ...props,
      },
      stubs: {
        ClipboardButton: true,
        GlButton: true,
        GlButtonGroup: true,
        GlIcon: true,
      },
    });
  };

  const findCloseButton = () => wrapper.findComponent('#image-lightbox-close');
  const findDownloadButton = () => wrapper.findComponent('[icon="download"]');
  const findClipboardButton = () => wrapper.findComponent(ClipboardButton);
  const findPrevButton = () => wrapper.findComponent('[icon="chevron-lg-left"]');
  const findNextButton = () => wrapper.findComponent('[icon="chevron-lg-right"]');
  const findImage = () => wrapper.find('img');
  const findFilenameLabel = () => wrapper.find('.js-image-lightbox-toolbar span');
  const findErrorIcon = () => wrapper.findComponent(GlIcon);
  const findLightboxContainer = () => wrapper.find('#lightbox');

  describe('visibility', () => {
    describe('when not visible', () => {
      beforeEach(() => {
        createComponent({ visible: false });
      });

      it('does not render the lightbox', () => {
        expect(findLightboxContainer().exists()).toBe(false);
      });
    });

    describe('when visible', () => {
      beforeEach(() => {
        createComponent({ visible: true });
      });

      it('renders the lightbox', () => {
        expect(findLightboxContainer().exists()).toBe(true);
      });

      it('adds body class', () => {
        expect(document.body.classList.contains('image-lightbox-open')).toBe(true);
      });

      it('adds keydown event listener', () => {
        const addEventListenerSpy = jest.spyOn(document, 'addEventListener');
        createComponent({ visible: true });

        expect(addEventListenerSpy).toHaveBeenCalledWith('keydown', expect.any(Function));
      });
    });
  });

  describe('image display', () => {
    beforeEach(() => {
      createComponent({ visible: true, startingImage: 0 }, mount);
    });

    it('displays the current image with correct src and alt', async () => {
      await nextTick();
      const image = findImage();
      expect(image.element.src).toBe(defaultImages[0].imageSrc);
      expect(image.element.alt).toBe(defaultImages[0].imageAlt);
    });

    describe('error state', () => {
      describe('when imageSrc is null', () => {
        beforeEach(() => {
          createComponent(
            {
              visible: true,
              images: [{ imageSrc: null, imageAlt: 'No image' }],
            },
            mount,
          );
        });

        it('shows error message', () => {
          expect(findErrorIcon().exists()).toBe(true);
          expect(wrapper.text()).toContain('Image could not be loaded.');
        });
      });

      describe('when image fails to load', () => {
        beforeEach(async () => {
          createComponent({ visible: true }, mount);

          const image = findImage();
          await image.trigger('error');
        });

        it('shows error message', () => {
          expect(findErrorIcon().exists()).toBe(true);
          expect(wrapper.text()).toContain('Image could not be loaded.');
        });
      });
    });
  });

  describe('navigation', () => {
    beforeEach(() => {
      createComponent({ visible: true, startingImage: 1 });
    });

    describe('previous button', () => {
      describe('when clicked', () => {
        beforeEach(async () => {
          findPrevButton().vm.$emit('click');
          await nextTick();
        });

        it('navigates to previous image', () => {
          expect(findImage().element.src).toBe(defaultImages[0].imageSrc);
          expect(findImage().element.alt).toBe(defaultImages[0].imageAlt);
        });
      });

      describe('when on first image', () => {
        beforeEach(async () => {
          findPrevButton().vm.$emit('click');
          await nextTick();
        });

        it('is disabled', () => {
          expect(findPrevButton().props('disabled')).toBe(true);
        });
      });

      it('is enabled on the second image', () => {
        expect(findPrevButton().props('disabled')).toBe(false);
      });
    });

    describe('next button', () => {
      describe('when clicked', () => {
        beforeEach(async () => {
          findNextButton().vm.$emit('click');
          await nextTick();
        });

        it('navigates to next image', () => {
          expect(findImage().element.src).toBe(defaultImages[2].imageSrc);
          expect(findImage().element.alt).toBe(defaultImages[2].imageAlt);
        });
      });

      describe('when on last image', () => {
        beforeEach(async () => {
          findNextButton().vm.$emit('click');
          await nextTick();
        });

        it('is disabled', () => {
          expect(findNextButton().props('disabled')).toBe(true);
        });
      });

      it('is enabled on the second image', () => {
        expect(findNextButton().props('disabled')).toBe(false);
      });
    });

    describe('when only one image', () => {
      beforeEach(() => {
        createComponent({
          visible: true,
          images: [defaultImages[0]],
        });
      });

      it('does not show navigation buttons', () => {
        expect(findPrevButton().exists()).toBe(false);
        expect(findNextButton().exists()).toBe(false);
      });
    });
  });

  describe('keyboard navigation', () => {
    beforeEach(() => {
      createComponent({ visible: true, startingImage: 1 });
    });

    it('closes on Escape key', async () => {
      const event = new KeyboardEvent('keydown', { key: 'Escape' });
      document.dispatchEvent(event);
      await nextTick();

      expect(findLightboxContainer().exists()).toBe(false);
      expect(wrapper.emitted('change')).toEqual([[false]]);
    });

    it('navigates to previous image on ArrowLeft key', async () => {
      const event = new KeyboardEvent('keydown', { key: 'ArrowLeft' });
      document.dispatchEvent(event);
      await nextTick();

      expect(findImage().element.src).toBe(defaultImages[0].imageSrc);
      expect(findImage().element.alt).toBe(defaultImages[0].imageAlt);
    });

    it('navigates to next image on ArrowRight key', async () => {
      const event = new KeyboardEvent('keydown', { key: 'ArrowRight' });
      document.dispatchEvent(event);
      await nextTick();

      expect(findImage().element.src).toBe(defaultImages[2].imageSrc);
      expect(findImage().element.alt).toBe(defaultImages[2].imageAlt);
    });
  });

  describe('toolbar actions', () => {
    beforeEach(() => {
      createComponent({ visible: true });
    });

    describe('close button', () => {
      describe('when clicked', () => {
        let removeEventListenerSpy;

        beforeEach(async () => {
          removeEventListenerSpy = jest.spyOn(document, 'removeEventListener');
          findCloseButton().vm.$emit('click');
          await nextTick();
        });

        it('closes the lightbox', () => {
          expect(findLightboxContainer().exists()).toBe(false);
          expect(wrapper.emitted('change')).toEqual([[false]]);
        });

        it('removes body class', () => {
          expect(document.body.classList.contains('image-lightbox-open')).toBe(false);
        });

        it('removes keydown listener', () => {
          expect(removeEventListenerSpy).toHaveBeenCalledWith('keydown', expect.any(Function));
        });
      });
    });

    describe('clipboard button', () => {
      it('passes correct props', () => {
        const clipboardButton = findClipboardButton();

        expect(clipboardButton.props()).toMatchObject({
          category: 'tertiary',
          icon: 'link',
          text: defaultImages[0].imageSrc,
          title: 'Copy image link',
          tooltipPlacement: 'bottom',
        });
      });
    });

    describe('download button', () => {
      it('has correct attributes for download', () => {
        const downloadButton = findDownloadButton();

        expect(downloadButton.props('icon')).toBe('download');
        expect(downloadButton.attributes('href')).toBe(defaultImages[0].imageSrc);
        expect(downloadButton.attributes('download')).toBe('image1.jpg');
        expect(downloadButton.attributes('title')).toBe('Download');
      });

      describe('filename extraction', () => {
        it('extracts filename from URL path', () => {
          createComponent({
            visible: true,
            images: [
              {
                imageSrc: 'https://example.com/path/to/my-image.png?query=param',
                imageAlt: 'Test',
              },
            ],
          });

          expect(findDownloadButton().attributes('download')).toBe('my-image.png');
        });

        it('handles relative URLs', () => {
          createComponent({
            visible: true,
            images: [{ imageSrc: '/uploads/relative-image.gif', imageAlt: 'Test' }],
          });

          expect(findDownloadButton().attributes('download')).toBe('relative-image.gif');
        });
      });
    });
  });

  describe('filename label', () => {
    it('renders the current image filename', () => {
      createComponent({ visible: true, startingImage: 0 });

      expect(findFilenameLabel().text()).toBe('image1.jpg');
    });

    describe('when navigating between images', () => {
      beforeEach(async () => {
        createComponent({ visible: true, startingImage: 0 });

        findNextButton().vm.$emit('click');
        await nextTick();
      });

      it('updates the filename', () => {
        expect(findFilenameLabel().text()).toBe('image2.png');
      });
    });

    it('decodes percent-encoded filenames', () => {
      createComponent({
        visible: true,
        images: [{ imageSrc: 'https://example.com/my%20image.png', imageAlt: 'Test' }],
      });

      expect(findFilenameLabel().text()).toBe('my image.png');
    });

    describe('when the filename contains malformed percent-encoding', () => {
      beforeEach(() => {
        createComponent({
          visible: true,
          images: [{ imageSrc: 'https://example.com/100%.png', imageAlt: 'Test' }],
        });
      });

      it('falls back to the raw filename', () => {
        expect(findFilenameLabel().text()).toBe('100%.png');
        expect(findDownloadButton().attributes('download')).toBe('100%.png');
      });
    });
  });

  describe('clicking on backdrop', () => {
    beforeEach(() => {
      createComponent({ visible: true });
    });

    describe('when clicking on image container', () => {
      beforeEach(async () => {
        const imageContainer = wrapper.find('.gl-cursor-zoom-out');
        imageContainer.trigger('click');
        await nextTick();
      });

      it('closes lightbox', () => {
        expect(findLightboxContainer().exists()).toBe(false);
        expect(wrapper.emitted('change')).toEqual([[false]]);
      });
    });

    describe('when clicking on header', () => {
      beforeEach(async () => {
        const header = wrapper.find('.gl-flex.gl-w-full.gl-items-center');
        header.trigger('click');
        await nextTick();
      });

      it('closes lightbox', () => {
        expect(findLightboxContainer().exists()).toBe(false);
        expect(wrapper.emitted('change')).toEqual([[false]]);
      });
    });
  });

  describe('focus', () => {
    describe('when becoming visible', () => {
      let focusSpy;

      beforeEach(async () => {
        focusSpy = jest.fn();
        const mockElement = { focus: focusSpy };

        document.getElementById = jest.fn((id) => {
          if (id === 'image-lightbox-close') return mockElement;
          return null;
        });

        createComponent({ visible: false });
        await wrapper.setProps({ visible: true });
        await nextTick();
        await nextTick(); // wait for the nextTick used in focusLightbox()
      });

      it('focuses close button', () => {
        expect(focusSpy).toHaveBeenCalled();
      });
    });
  });

  describe('carousel reset', () => {
    it('resets currentImage to startingImage after the lightbox is reopened', async () => {
      createComponent({ visible: true, startingImage: 1 });

      expect(findImage().element.src).toBe(defaultImages[1].imageSrc);

      findNextButton().vm.$emit('click');
      await nextTick();

      expect(findImage().element.src).toBe(defaultImages[2].imageSrc);

      await wrapper.setProps({ visible: false });
      await nextTick();

      await wrapper.setProps({ visible: true, startingImage: 0 });
      await nextTick();

      expect(findImage().element.src).toBe(defaultImages[0].imageSrc);
    });

    it('resets currentImage even if the startingImage value does not change', async () => {
      createComponent({ visible: true, startingImage: 0 });

      expect(findImage().element.src).toBe(defaultImages[0].imageSrc);

      findNextButton().vm.$emit('click');
      await nextTick();
      findNextButton().vm.$emit('click');
      await nextTick();

      expect(findImage().element.src).toBe(defaultImages[2].imageSrc);

      await wrapper.setProps({ visible: false });
      await nextTick();

      await wrapper.setProps({ visible: true, startingImage: 0 });
      await nextTick();

      expect(findImage().element.src).toBe(defaultImages[0].imageSrc);
    });
  });
});

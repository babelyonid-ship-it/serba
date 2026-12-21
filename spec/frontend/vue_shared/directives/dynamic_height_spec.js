import { shallowMount } from '@vue/test-utils';
import DynamicHeight from '~/vue_shared/directives/dynamic_height';

// Mock the utility class
jest.mock('~/vue_shared/utils/dynamic_height', () => ({
  DynamicHeightManager: jest.fn().mockImplementation((element, options) => ({
    element,
    options,
    init: jest.fn(),
    updateOptions: jest.fn(),
    destroy: jest.fn(),
  })),
}));

describe('v-dynamic-height directive', () => {
  let wrapper;
  let mockElement;

  const createComponent = (directiveValue = undefined) => {
    const component = {
      directives: {
        DynamicHeight,
      },
      data() {
        return {
          directiveOptions: directiveValue,
        };
      },
      template: `
        <div v-dynamic-height="directiveOptions" data-testid="test-element">
          Test content
        </div>
      `,
    };

    wrapper = shallowMount(component, { attachTo: document.body });
    mockElement = wrapper.find('[data-testid="test-element"]').element;
  };

  describe('inserted hook', () => {
    describe('when no value provided', () => {
      beforeEach(() => {
        createComponent();
      });

      it('initializes DynamicHeightManager with default options', () => {
        expect(mockElement.GL_DYNAMIC_HEIGHT).toBeDefined();
        expect(mockElement.GL_DYNAMIC_HEIGHT.init).toHaveBeenCalled();
        expect(mockElement.GL_DYNAMIC_HEIGHT.options).toEqual({});
      });
    });

    describe('when object value provided', () => {
      const customOptions = {
        closest: '.custom-wrapper',
        minHeight: 300,
        debounce: 100,
      };

      beforeEach(() => {
        createComponent(customOptions);
      });

      it('initializes DynamicHeightManager with custom options', () => {
        expect(mockElement.GL_DYNAMIC_HEIGHT).toBeDefined();
        expect(mockElement.GL_DYNAMIC_HEIGHT.init).toHaveBeenCalled();
        expect(mockElement.GL_DYNAMIC_HEIGHT.options).toEqual(customOptions);
      });
    });

    it('does not reinitialize if manager already exists', () => {
      createComponent();

      const originalManager = mockElement.GL_DYNAMIC_HEIGHT;

      // Simulate calling inserted again
      DynamicHeight.inserted(mockElement, { value: {} });

      expect(mockElement.GL_DYNAMIC_HEIGHT).toBe(originalManager);
    });
  });

  describe('componentUpdated hook', () => {
    describe('when directive value changes', () => {
      const newOptions = { minHeight: 400, closest: '.new-wrapper' };
      let manager;

      beforeEach(() => {
        createComponent({ minHeight: 300 });

        manager = mockElement.GL_DYNAMIC_HEIGHT;

        // Manually trigger componentUpdated since Vue Test Utils doesn't automatically call directive hooks
        DynamicHeight.componentUpdated(mockElement, { value: newOptions });
      });

      it('updates options', () => {
        expect(manager.updateOptions).toHaveBeenCalledWith(newOptions);
      });
    });

    describe('when manager does not exist', () => {
      beforeEach(() => {
        createComponent();

        delete mockElement.GL_DYNAMIC_HEIGHT;
      });

      it('does not throw', () => {
        expect(() => {
          DynamicHeight.componentUpdated(mockElement, { value: {} });
        }).not.toThrow();
      });
    });
  });

  describe('unbind hook', () => {
    it('destroys the manager and cleans up references', () => {
      createComponent();

      const manager = mockElement.GL_DYNAMIC_HEIGHT;
      expect(manager).toBeDefined();

      DynamicHeight.unbind(mockElement);

      expect(manager.destroy).toHaveBeenCalled();
      expect(mockElement.GL_DYNAMIC_HEIGHT).toBeNull();
    });

    describe('when manager does not exist', () => {
      beforeEach(() => {
        createComponent();

        delete mockElement.GL_DYNAMIC_HEIGHT;
      });

      it('does not throw', () => {
        expect(() => {
          DynamicHeight.unbind(mockElement);
        }).not.toThrow();
      });
    });
  });

  describe('integration with Vue lifecycle', () => {
    it('properly initializes and cleans up during component lifecycle', () => {
      createComponent({
        closest: '.content-wrapper',
        minHeight: 500,
      });

      const manager = mockElement.GL_DYNAMIC_HEIGHT;
      expect(manager.init).toHaveBeenCalled();

      wrapper.destroy();

      expect(manager.destroy).toHaveBeenCalled();
    });

    it('handles multiple directive updates', () => {
      createComponent({ minHeight: 300 });

      const manager = mockElement.GL_DYNAMIC_HEIGHT;

      // First update
      DynamicHeight.componentUpdated(mockElement, { value: { minHeight: 400 } });

      // Second update
      DynamicHeight.componentUpdated(mockElement, {
        value: { minHeight: 500, closest: '.new-wrapper' },
      });

      expect(manager.updateOptions).toHaveBeenCalledTimes(2);
      expect(manager.updateOptions).toHaveBeenLastCalledWith({
        minHeight: 500,
        closest: '.new-wrapper',
      });
    });
  });
});

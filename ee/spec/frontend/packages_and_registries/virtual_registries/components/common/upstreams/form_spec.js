import { GlForm, GlFormGroup } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import UpstreamForm from 'ee/packages_and_registries/virtual_registries/components/common/upstreams/form.vue';
import TestUpstreamButton from 'ee/packages_and_registries/virtual_registries/components/common/upstreams/test_button.vue';
import ContainerRoutes from 'ee/packages_and_registries/virtual_registries/pages/container/routes';

describe('UpstreamForm', () => {
  let wrapper;

  const upstream = {
    id: 1,
    name: 'foo',
    url: 'https://example.com',
    description: 'bar',
    username: 'bax',
    cacheValidityHours: 48,
    metadataCacheValidityHours: 48,
  };

  const defaultProvide = {
    mavenCentralUrl: 'https://repo1.maven.org/maven2',
    isMavenUpstream: true,
  };

  const createComponent = ({ props = {}, provide = {}, stubs = {} } = {}) => {
    wrapper = shallowMountExtended(UpstreamForm, {
      propsData: props,
      provide: {
        ...defaultProvide,
        ...provide,
      },
      stubs: {
        ...stubs,
      },
    });
  };

  const findForm = () => wrapper.findComponent(GlForm);
  const findNameInput = () => wrapper.findComponentByTestId('name-input');
  const findUpstreamUrlInput = () => wrapper.findComponentByTestId('upstream-url-input');
  const findUpstreamUrlDescription = () => wrapper.findByTestId('upstream-url-description');
  const findDescriptionInput = () => wrapper.findComponentByTestId('description-input');
  const findUsernameInput = () => wrapper.findComponentByTestId('username-input');
  const findPasswordInput = () => wrapper.findComponentByTestId('password-input');
  const findCacheValidityHoursInput = () =>
    wrapper.findComponentByTestId('cache-validity-hours-input');
  const findMetadataCacheValidityHoursInput = () =>
    wrapper.findComponentByTestId('metadata-cache-validity-hours-input');
  const findSubmitButton = () => wrapper.findByTestId('submit-button');
  const findCancelButton = () => wrapper.findComponentByTestId('cancel-button');
  const findTestUpstreamButton = () => wrapper.findComponent(TestUpstreamButton);

  beforeEach(() => {
    createComponent();
  });

  describe('renders', () => {
    it('renders Form', () => {
      expect(findForm().exists()).toBe(true);
    });

    describe('inputs', () => {
      it('renders Name input', () => {
        expect(findNameInput().exists()).toBe(true);
      });

      it('renders Upstream URL input', () => {
        expect(findUpstreamUrlInput().exists()).toBe(true);
      });

      it('renders Description input', () => {
        expect(findDescriptionInput().exists()).toBe(true);
      });

      it('renders Username input', () => {
        expect(findUsernameInput().exists()).toBe(true);
      });

      it('renders Password input', () => {
        expect(findPasswordInput().exists()).toBe(true);
      });

      it('renders Artifact cache validity hours input', () => {
        expect(findCacheValidityHoursInput().props('value')).toBe(24);
      });

      describe('when isMavenUpstream is true', () => {
        it('renders Metadata cache validity hours input', () => {
          expect(findMetadataCacheValidityHoursInput().props('value')).toBe(24);
        });
      });

      describe('when isMavenUpstream is false', () => {
        beforeEach(() => {
          createComponent({
            provide: {
              isMavenUpstream: false,
            },
          });
        });

        it('does not render Metadata cache validity hours input', () => {
          expect(findMetadataCacheValidityHoursInput().exists()).toBe(false);
        });
      });

      describe('when URL field is set to maven central', () => {
        beforeEach(() => {
          findUpstreamUrlInput().vm.$emit('input', defaultProvide.mavenCentralUrl);
        });

        it('sets Artifact cache validity hours input to readonly & value to 0', () => {
          expect(findCacheValidityHoursInput().props('value')).toBe(0);
          expect(findCacheValidityHoursInput().props('readonly')).toBe(true);
        });
      });
    });

    describe('inputs when upstream prop is set', () => {
      beforeEach(() => {
        createComponent({
          props: { upstream },
        });
      });

      it('renders Name input', () => {
        expect(findNameInput().props('value')).toBe('foo');
      });

      it('renders Upstream URL input', () => {
        expect(findUpstreamUrlInput().props('value')).toBe('https://example.com');
      });

      it('renders Description input', () => {
        expect(findDescriptionInput().props('value')).toBe('bar');
      });

      it('renders Username input', () => {
        expect(findUsernameInput().props('value')).toBe('bax');
      });

      it('renders Password input', () => {
        expect(findPasswordInput().props('value')).toBe('');
        expect(findPasswordInput().props('placeholder')).toBe('*****');
      });

      it('renders Artifact cache validity hours input', () => {
        expect(findCacheValidityHoursInput().props('value')).toBe(48);
      });

      it('renders Metadata cache validity hours input', () => {
        expect(findMetadataCacheValidityHoursInput().props('value')).toBe(48);
      });
    });

    describe('buttons', () => {
      it('renders Create upstream button', () => {
        expect(findSubmitButton().text()).toBe('Create upstream');
      });

      it('renders Cancel button', () => {
        expect(findCancelButton().text()).toBe('Cancel');
        expect(findCancelButton().props('href')).toBe('');
        expect(findCancelButton().props('to')).toEqual({});
      });

      describe('when upstream exists', () => {
        beforeEach(() => {
          createComponent({ props: { upstream } });
        });

        it('renders `Save changes` button', () => {
          expect(findSubmitButton().text()).toBe('Save changes');
        });
      });

      describe('when upstream exists and routes are injected', () => {
        beforeEach(() => {
          createComponent({
            props: { upstream },
            provide: {
              routes: ContainerRoutes,
            },
          });
        });

        it('sets route to Cancel button', () => {
          expect(findCancelButton().props('to')).toEqual({
            name: ContainerRoutes.showUpstreamRouteName,
            params: { id: upstream.id },
          });
        });
      });

      describe('when `upstreamPath` is provided', () => {
        beforeEach(() => {
          createComponent({
            provide: {
              upstreamPath: 'upstream_path',
            },
          });
        });

        it('sets upstreamPath to Cancel button href attribute', () => {
          expect(findCancelButton().props('href')).toBe('upstream_path');
        });
      });
    });

    describe('Upstream URL field description', () => {
      describe('when creating new upstream', () => {
        beforeEach(() => {
          createComponent({
            stubs: {
              GlFormGroup,
            },
          });
        });

        it('shows default description', () => {
          expect(findUpstreamUrlDescription().text()).toContain(
            'You can add GitLab-hosted repositories as upstreams',
          );
          expect(findUpstreamUrlDescription().text()).not.toContain(
            'Changing the URL will clear the username',
          );
        });
      });

      describe('when editing existing upstream', () => {
        beforeEach(() => {
          createComponent({
            props: { upstream },
            stubs: {
              GlFormGroup,
            },
          });
        });

        it('shows warning description', () => {
          expect(findUpstreamUrlDescription().text()).toContain(
            'You can add GitLab-hosted repositories as upstreams',
          );
          expect(findUpstreamUrlDescription().text()).toContain(
            'Changing the URL will clear the username and password',
          );
        });
      });
    });
  });

  describe('emits events', () => {
    describe('with a valid upstream', () => {
      beforeEach(() => {
        createComponent({ props: { upstream } });
      });

      it('emits submit event on form submission', () => {
        findForm().vm.$emit('submit', { preventDefault: () => {} });

        const submittedEvent = wrapper.emitted('submit');
        const [eventParams] = submittedEvent[0];

        expect(Boolean(submittedEvent)).toBe(true);
        expect(eventParams).toEqual(
          expect.objectContaining({
            name: 'foo',
            url: 'https://example.com',
            description: 'bar',
            username: 'bax',
            cacheValidityHours: 48,
            metadataCacheValidityHours: 48,
          }),
        );
      });
    });

    describe('when isMavenUpstream is false', () => {
      beforeEach(() => {
        createComponent({
          props: { upstream },
          provide: {
            isMavenUpstream: false,
          },
        });
      });

      it('emits submit event without metadataCacheValidityHours', () => {
        findForm().vm.$emit('submit', { preventDefault: () => {} });

        const submittedEvent = wrapper.emitted('submit');
        const [eventParams] = submittedEvent[0];

        expect(Boolean(submittedEvent)).toBe(true);
        expect(eventParams).toEqual(
          expect.objectContaining({
            name: 'foo',
            url: 'https://example.com',
            description: 'bar',
            username: 'bax',
            cacheValidityHours: 48,
          }),
        );
        expect(eventParams.metadataCacheValidityHours).toBeUndefined();
      });
    });

    describe('when URL is maven central', () => {
      beforeEach(() => {
        createComponent({ props: { upstream } });

        findUpstreamUrlInput().vm.$emit('input', defaultProvide.mavenCentralUrl);
      });

      it('emits submit event with cacheValidityHours set to 0', () => {
        findForm().vm.$emit('submit', { preventDefault: () => {} });

        const submittedEvent = wrapper.emitted('submit');
        const [eventParams] = submittedEvent[0];

        expect(Boolean(submittedEvent)).toBe(true);
        expect(eventParams).toEqual(
          expect.objectContaining({
            name: 'foo',
            url: defaultProvide.mavenCentralUrl,
            description: 'bar',
            username: '',
            cacheValidityHours: 0,
            metadataCacheValidityHours: 48,
          }),
        );
      });
    });

    describe('when the form is not valid', () => {
      beforeEach(() => {
        createComponent({ props: { upstream: { ...upstream, url: 'ftp://hello' } } });
      });

      it('does not emit a submit event', () => {
        findForm().vm.$emit('submit', { preventDefault: () => {} });

        const submittedEvent = wrapper.emitted('submit');

        expect(Boolean(submittedEvent)).toBe(false);
      });
    });

    it('emits cancel event on Cancel button click', () => {
      findCancelButton().vm.$emit('click');
      expect(Boolean(wrapper.emitted('cancel'))).toBe(true);
      expect(wrapper.emitted('cancel')[0]).toEqual([]);
    });
  });

  describe('test upstream button', () => {
    it('renders Test upstream button component', () => {
      expect(findTestUpstreamButton().props()).toStrictEqual({
        disabled: true,
        upstreamId: null,
        url: '',
        username: '',
        password: '',
      });
    });

    it('enables button if valid URL is provided', async () => {
      await findUpstreamUrlInput().vm.$emit('input', 'https://gitlab.com');

      expect(findTestUpstreamButton().props('disabled')).toBe(false);
      expect(findTestUpstreamButton().props('username')).toBe('');
    });

    it('disables button if username is provided but password is not', async () => {
      await findUpstreamUrlInput().vm.$emit('input', 'https://gitlab.com');

      expect(findTestUpstreamButton().props('disabled')).toBe(false);

      await findUsernameInput().vm.$emit('input', 'username');

      expect(findTestUpstreamButton().props('disabled')).toBe(true);
    });

    describe('when upstream prop is set', () => {
      beforeEach(() => {
        createComponent({
          props: { upstream },
        });
      });

      it('renders Test upstream button component', () => {
        expect(findTestUpstreamButton().props()).toStrictEqual({
          disabled: false,
          upstreamId: upstream.id,
          url: upstream.url,
          username: upstream.username,
          password: '',
        });
      });
    });

    describe('when the form is not valid', () => {
      beforeEach(() => {
        createComponent({
          props: { upstream: { ...upstream, url: 'ftp://hello' } },
        });
      });

      it('disables test upstream button component', () => {
        expect(findTestUpstreamButton().props('disabled')).toBe(true);
      });
    });
  });

  describe('URL change behavior when editing upstream', () => {
    beforeEach(() => {
      createComponent({
        props: { upstream },
      });
    });

    it('clears username and password on URL change', async () => {
      expect(findUsernameInput().props('value')).toBe('bax');
      expect(findPasswordInput().props('placeholder')).toBe('*****');

      await findUpstreamUrlInput().vm.$emit('input', 'https://different-url.com');

      expect(findUsernameInput().props('value')).toBe('');
      expect(findPasswordInput().props('value')).toBe('');
      expect(findPasswordInput().props('placeholder')).toBe('');
    });

    it('restores username and password placeholder on URL change back to original', async () => {
      await findUpstreamUrlInput().vm.$emit('input', 'https://different-url.com');

      expect(findUsernameInput().props('value')).toBe('');
      expect(findPasswordInput().props('placeholder')).toBe('');

      await findUpstreamUrlInput().vm.$emit('input', 'https://example.com');

      expect(findUsernameInput().props('value')).toBe('bax');
      expect(findPasswordInput().props('placeholder')).toBe('*****');
    });

    it('does not restore credentials on URL change to a different URL', async () => {
      await findUpstreamUrlInput().vm.$emit('input', 'https://different-url.com');

      expect(findUsernameInput().props('value')).toBe('');

      await findUpstreamUrlInput().vm.$emit('input', 'https://another-url.com');

      expect(findUsernameInput().props('value')).toBe('');
      expect(findPasswordInput().props('placeholder')).toBe('');
    });

    describe('when upstream has no username', () => {
      beforeEach(() => {
        createComponent({
          props: { upstream: { ...upstream, username: '' } },
        });
      });

      it('does not show password placeholder', async () => {
        expect(findPasswordInput().props('placeholder')).toBe('');

        await findUpstreamUrlInput().vm.$emit('input', 'https://different-url.com');

        expect(findPasswordInput().props('placeholder')).toBe('');
      });
    });
  });

  describe('URL change behavior when creating new upstream', () => {
    beforeEach(() => {
      createComponent();
    });

    it('does not clear username on URL change of a new upstream', async () => {
      await findUsernameInput().vm.$emit('input', 'testuser');
      await findUpstreamUrlInput().vm.$emit('input', 'https://example.com');

      expect(findUsernameInput().props('value')).toBe('testuser');

      await findUpstreamUrlInput().vm.$emit('input', 'https://different-url.com');

      expect(findUsernameInput().props('value')).toBe('testuser');
    });
  });
});

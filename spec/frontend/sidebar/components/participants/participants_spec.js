import { GlButton } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import Participants from '~/sidebar/components/participants/participants.vue';
import UserAvatarImage from '~/vue_shared/components/user_avatar/user_avatar_image.vue';

describe('Participants component', () => {
  /** @type {import('helpers/vue_test_utils_helper').ExtendedWrapper} */
  let wrapper;

  const participant = {
    id: 1,
    state: 'active',
    username: 'marcene',
    name: 'Allie Will',
    webUrl: 'http://test.host/marcene',
    webPath: '/marcene',
    avatarUrl: 'gravatar.com/avatar/xxx',
  };

  const participants = [participant, { ...participant, id: 2 }, { ...participant, id: 3 }];

  const findMoreParticipantsButton = () => wrapper.findComponent(GlButton);
  const findParticipantsAuthor = () => wrapper.findAll('.author-link');

  const mountComponent = (propsData) => shallowMount(Participants, { propsData });

  describe('expanded sidebar state', () => {
    describe('when only showing visible participants', () => {
      let numberOfLessParticipants;

      beforeEach(() => {
        numberOfLessParticipants = 2;
        wrapper = mountComponent({ participants, numberOfLessParticipants });
      });

      it('shows an avatar only for each participant under the limit', () => {
        expect(findParticipantsAuthor()).toHaveLength(numberOfLessParticipants);
      });
    });

    it('participants link has data attributes and class present for popover support', () => {
      const numberOfLessParticipants = 2;
      wrapper = mountComponent({ participants, numberOfLessParticipants });

      const participantsLink = wrapper.find('.js-user-link');

      expect(participantsLink.attributes()).toMatchObject({
        href: participant.webPath,
        'data-user-id': `${participant.id}`,
        'data-username': `${participant.username}`,
      });
    });

    it('shows each avatar from the participant `avatarUrl`', () => {
      wrapper = mountComponent({ participants, numberOfLessParticipants: 2 });

      expect(wrapper.findComponent(UserAvatarImage).props('imgSrc')).toBe(participant.avatarUrl);
    });

    describe('when only showing all participants', () => {
      beforeEach(async () => {
        wrapper = mountComponent({ participants, numberOfLessParticipants: 2 });
        await findMoreParticipantsButton().vm.$emit('click');
      });

      it('each has an avatar', () => {
        expect(findParticipantsAuthor()).toHaveLength(participants.length);
      });
    });

    describe('when they can all be shown', () => {
      let numberOfLessParticipants;

      beforeEach(() => {
        numberOfLessParticipants = 100;
        wrapper = mountComponent({ participants, numberOfLessParticipants });
      });

      it('does not have more participants link', () => {
        expect(participants.length).toBeLessThan(numberOfLessParticipants);
        expect(findMoreParticipantsButton().exists()).toBe(false);
      });
    });

    describe('when too many participants', () => {
      beforeEach(() => {
        wrapper = mountComponent({ participants, numberOfLessParticipants: 2 });
      });

      it('has more participants link to show more', () => {
        expect(findMoreParticipantsButton().text()).toBe('+ 1 more');
      });
    });

    describe('when too many participants and already showing them', () => {
      beforeEach(async () => {
        wrapper = mountComponent({ participants, numberOfLessParticipants: 2 });
        await findMoreParticipantsButton().vm.$emit('click');
      });

      it('has more participants link to show less', () => {
        expect(findMoreParticipantsButton().text()).toBe('- show less');
      });
    });

    describe('participant label', () => {
      describe.each`
        numberOfLessParticipants | participantCount | expectedParticipantsText | expectedButtonText
        ${undefined}             | ${222}           | ${'222 Participants'}    | ${'+ 214 more'}
        ${2}                     | ${222}           | ${'222 Participants'}    | ${'+ 220 more'}
        ${2}                     | ${0}             | ${'3 Participants'}      | ${'+ 1 more'}
        ${2}                     | ${null}          | ${'3 Participants'}      | ${'+ 1 more'}
        ${2}                     | ${undefined}     | ${'3 Participants'}      | ${'+ 1 more'}
      `(
        'when numberOfLessParticipants=$numberOfLessParticipants and participantCount=$participantCount',
        ({
          numberOfLessParticipants,
          participantCount,
          expectedParticipantsText,
          expectedButtonText,
        }) => {
          beforeEach(() => {
            wrapper = mountComponent({ participants, numberOfLessParticipants, participantCount });
          });

          it('displays correct label', () => {
            expect(wrapper.text()).toContain(expectedParticipantsText);
            expect(findMoreParticipantsButton().text()).toBe(expectedButtonText);
          });
        },
      );
    });
  });
});

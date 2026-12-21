import $ from 'jquery';
import MockAdapter from 'axios-mock-adapter';
import 'vendor/bootstrap/js/src/collapse';
import '~/commons/bootstrap';
import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import waitForPromises from 'helpers/wait_for_promises';
import { createMirrorForm } from 'jest/mirrors/mock_data';
import { createAlert } from '~/alert';
import axios from '~/lib/utils/axios_utils';
import {
  HTTP_STATUS_BAD_REQUEST,
  HTTP_STATUS_INTERNAL_SERVER_ERROR,
} from '~/lib/utils/http_status';
import MirrorRepos from '~/mirrors/mirror_repos';
import SSHMirror from '~/mirrors/ssh_mirror';

jest.mock('~/alert');

describe('SSHMirror', () => {
  const SSH_ENDPOINT = '/project/mirror/ssh_host_keys';

  let sshMirror;
  let mock;

  const findRepositoryUrlInput = () => document.querySelector('.js-repo-url');
  const findHostKeysSection = () => document.querySelector('.js-ssh-host-keys-section');
  const findKnownHostsInput = () => document.querySelector('.js-known-hosts');
  const findFingerprintsList = () => document.querySelector('.js-fingerprints-list');
  const findDetectHostKeysButton = () => document.querySelector('.js-detect-host-keys');
  const findSpinner = () => document.querySelector('.js-spinner');

  beforeEach(() => {
    mock = new MockAdapter(axios);

    setHTMLFixture(`
      <form class="js-mirror-form" data-project-mirror-ssh-endpoint="${SSH_ENDPOINT}">
        <input class="js-repo-url" required pattern="(ssh|http|https|git)://.+" />
        <select class="js-mirror-auth-type">
          <option value="password">Password</option>
          <option value="ssh_public_key">SSH public key</option>
        </select>
        <input class="js-hidden-mirror-auth-type" />
        <div class="js-well-password-auth collapse"></div>
        <div class="js-ssh-host-keys-section collapse">
          <button class="js-detect-host-keys" type="button">
            <span class="js-spinner gl-hidden"></span>
            Detect host keys
          </button>
          <button class="btn-show-advanced" type="button">Input host keys manually</button>
          <div class="js-fingerprint-ssh-info">
            <div class="js-fingerprint-verification"></div>
            <div class="js-fingerprints-list"></div>
          </div>
          <textarea class="js-known-hosts"></textarea>
        </div>
      </form>
    `);

    sshMirror = new SSHMirror('.js-mirror-form');
    sshMirror.init();
    jest.runAllTimers();
  });

  afterEach(() => {
    sshMirror.destroy();
    resetHTMLFixture();
    mock.restore();
  });

  it('hides the host key buttons by default', () => {
    expect(findHostKeysSection().classList).not.toContain('show');
  });

  describe('when an SSH URL is entered without a keystroke', () => {
    beforeEach(() => {
      findRepositoryUrlInput().value = 'ssh://git@example.com/group/project.git';
      $(findRepositoryUrlInput()).trigger('input');
      jest.runAllTimers();
    });

    it('shows the host key buttons', () => {
      expect(findHostKeysSection().classList).toContain('show');
    });
  });

  describe('when known hosts change without a keystroke', () => {
    beforeEach(() => {
      findKnownHostsInput().value = 'example.com ssh-ed25519 AAAA';
      $(findKnownHostsInput()).trigger('input');
    });

    it('invalidates fingerprints', () => {
      expect(findFingerprintsList().classList).toContain('invalidate');
    });
  });

  describe('when host key detection fails', () => {
    const detectHostKeys = async () => {
      $(findDetectHostKeysButton()).trigger('click');
      await waitForPromises();
    };

    describe('with an error message from the server', () => {
      beforeEach(async () => {
        mock
          .onGet(new RegExp(SSH_ENDPOINT))
          .reply(HTTP_STATUS_BAD_REQUEST, { message: 'Invalid URL' });
        await detectHostKeys();
      });

      it('shows the server message in an alert', () => {
        expect(createAlert).toHaveBeenCalledWith({ message: 'Invalid URL' });
      });

      it('hides the spinner and enables the button again', () => {
        expect(findSpinner().classList).toContain('gl-hidden');
        expect(findDetectHostKeysButton()).not.toBeDisabled();
      });

      it('shows the spinner and disables the button on the next detection', () => {
        mock.onGet(new RegExp(SSH_ENDPOINT)).reply(() => new Promise(() => {}));
        $(findDetectHostKeysButton()).trigger('click');

        expect(findDetectHostKeysButton()).toBeDisabled();
        expect(findSpinner().classList).not.toContain('gl-hidden');
      });
    });

    describe('without an error message from the server', () => {
      it.each([
        ['with no response body', undefined],
        ['with a response body that lacks a message', {}],
      ])('shows the default message in an alert %s', async (_description, body) => {
        mock.onGet(new RegExp(SSH_ENDPOINT)).reply(HTTP_STATUS_INTERNAL_SERVER_ERROR, body);
        await detectHostKeys();

        expect(createAlert).toHaveBeenCalledWith({
          message: 'An error occurred while detecting host keys',
        });
      });
    });

    describe('without a response', () => {
      beforeEach(async () => {
        mock.onGet(new RegExp(SSH_ENDPOINT)).networkError();
        await detectHostKeys();
      });

      it('shows the default message in an alert', () => {
        expect(createAlert).toHaveBeenCalledWith({
          message: 'An error occurred while detecting host keys',
        });
      });
    });
  });
});

describe('SSHMirror with MirrorRepos', () => {
  afterEach(() => {
    resetHTMLFixture();
  });

  it('keeps the MirrorRepos URL listener after destroy', () => {
    setHTMLFixture(`<div class="js-mirror-settings">${createMirrorForm()}</div>`);
    const mirrorRepos = new MirrorRepos(document.querySelector('.js-mirror-settings'));
    mirrorRepos.init();

    mirrorRepos.sshMirror.destroy();

    const urlInput = document.querySelector('.js-mirror-url');
    urlInput.value = 'https://example.com/updated.git';
    $(urlInput).trigger('input');
    jest.runOnlyPendingTimers();

    expect(document.querySelector('.js-mirror-url-hidden').value).toBe(
      'https://example.com/updated.git',
    );
  });
});

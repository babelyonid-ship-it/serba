import { print } from 'graphql';
import { gql } from '@apollo/client/core';
import cable from '~/actioncable_consumer';
import ActionCableLink from '~/actioncable_link';

// Mock uuids module for determinism
jest.mock('~/lib/utils/uuids', () => ({
  uuids: () => ['testuuid'],
}));

const TEST_OPERATION = {
  query: gql`
    query foo {
      project {
        id
      }
    }
  `,
  operationName: 'foo',
  variables: [],
};

/**
 * Create an observer that passes calls to the given spy.
 *
 * This helps us assert which calls were made in what order.
 */
const createSpyObserver = (spy) => ({
  next: (...args) => spy('next', ...args),
  error: (...args) => spy('error', ...args),
  complete: (...args) => spy('complete', ...args),
});

const notify = (...notifications) => {
  notifications.forEach((data) => cable.subscriptions.notifyAll('received', data));
};

const getSubscriptionCount = () => cable.subscriptions.subscriptions.length;

describe('~/actioncable_link', () => {
  let cableLink;

  beforeEach(() => {
    jest.spyOn(cable.subscriptions, 'create');

    cableLink = new ActionCableLink();
  });

  describe('request', () => {
    let subscription;
    let spy;
    let onSubscriptionConfirmed;

    beforeEach(() => {
      spy = jest.fn();
      onSubscriptionConfirmed = jest.fn();
      subscription = cableLink
        .request({ ...TEST_OPERATION, getContext: () => ({ onSubscriptionConfirmed }) })
        .subscribe(createSpyObserver(spy));
    });

    afterEach(() => {
      subscription.unsubscribe();
    });

    it('creates a subscription', () => {
      expect(getSubscriptionCount()).toBe(1);
      expect(cable.subscriptions.create).toHaveBeenCalledWith(
        {
          channel: 'GraphqlChannel',
          nonce: 'testuuid',
          ...TEST_OPERATION,
          query: print(TEST_OPERATION.query),
        },
        { received: expect.any(Function), connected: expect.any(Function) },
      );
    });

    describe('when "unsubscribe"', () => {
      beforeEach(() => {
        subscription.unsubscribe();
      });

      it('unsubscribes underlying cable subscription', () => {
        expect(getSubscriptionCount()).toBe(0);
      });
    });

    describe('when receives data', () => {
      beforeEach(() => {
        notify(
          { result: 'test result', more: true },
          { result: 'test result 2', more: true },
          { result: 'test result 3' },
          { result: 'test result 4' },
        );
      });

      it('triggers observer until no ".more"', () => {
        expect(spy.mock.calls).toEqual([
          ['next', 'test result'],
          ['next', 'test result 2'],
          ['next', 'test result 3'],
          ['complete'],
        ]);
      });
    });

    describe('when receives errors', () => {
      beforeEach(() => {
        notify(
          { result: 'test result', more: true },
          { result: 'test result 2', errors: ['boom!'], more: true },
          { result: 'test result 3' },
        );
      });

      it('triggers observer', () => {
        expect(spy.mock.calls).toEqual([
          ['next', 'test result'],
          ['error', ['boom!']],
        ]);
      });
    });

    it('emits "actioncable:reconnected" event on reconnected', () => {
      const eventSpy = jest.spyOn(document, 'dispatchEvent');

      cable.subscriptions.subscriptions[0].connected({ reconnected: true });

      expect(eventSpy).toHaveBeenCalledWith(new CustomEvent('actioncable:reconnected'));
    });

    it('does not emit "actioncable:reconnected" event on initial connection', () => {
      const eventSpy = jest.spyOn(document, 'dispatchEvent');

      cable.subscriptions.subscriptions[0].connected({ reconnected: false });

      expect(eventSpy).not.toHaveBeenCalled();
    });

    it('does not call onSubscriptionConfirmed from the context before confirmation', () => {
      expect(onSubscriptionConfirmed).not.toHaveBeenCalled();
    });

    describe.each([false, true])('when confirmed with reconnected: %s', (reconnected) => {
      beforeEach(() => {
        cable.subscriptions.subscriptions[0].connected({ reconnected });
      });

      it('calls onSubscriptionConfirmed from the context', () => {
        expect(onSubscriptionConfirmed).toHaveBeenCalledTimes(1);
      });
    });
  });
});

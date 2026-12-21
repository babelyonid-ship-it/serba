# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::CrossProjectAccess::CheckCollection do
  subject(:collection) { described_class.new }

  describe '#add_collection' do
    it 'merges the checks of 2 collections' do
      initial_check = instance_double(Gitlab::CrossProjectAccess::CheckInfo)
      collection.add_check(initial_check)

      other_collection = described_class.new
      other_check = instance_double(Gitlab::CrossProjectAccess::CheckInfo)
      other_collection.add_check(other_check)

      shared_check = instance_double(Gitlab::CrossProjectAccess::CheckInfo)
      other_collection.add_check(shared_check)
      collection.add_check(shared_check)

      collection.add_collection(other_collection)

      expect(collection.checks).to contain_exactly(initial_check, shared_check, other_check)
    end
  end

  describe '#should_run?' do
    def fake_check(run, skip)
      check = instance_double(Gitlab::CrossProjectAccess::CheckInfo)
      allow(check).to receive_messages(should_run?: run, should_skip?: skip, skip: skip)

      check
    end

    it 'returns true if one of the check says it should run' do
      check = fake_check(true, false)
      other_check = fake_check(false, false)

      collection.add_check(check)
      collection.add_check(other_check)

      expect(collection.should_run?(Object.new)).to be_truthy
    end

    it 'returns false if one of the check says it should be skipped' do
      check = fake_check(true, false)
      other_check = fake_check(false, true)

      collection.add_check(check)
      collection.add_check(other_check)

      expect(collection.should_run?(Object.new)).to be_falsey
    end
  end
end

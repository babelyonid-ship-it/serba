# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Deploy key factories', feature_category: :continuous_delivery do
  using RSpec::Parameterized::TableSyntax

  where(:factory, :key_class) do
    :deploy_key          | DeployKey
    :another_key         | Key
    :another_deploy_key  | DeployKey
    :rsa_deploy_key_2048 | DeployKey
    :rsa_deploy_key_5120 | DeployKey
  end

  with_them do
    before do
      Gitlab::ExclusiveLease.set_skip_transaction_check_flag(nil)
    end

    it 'leaves the lease transaction check on for a key that is built and not saved' do
      build(factory)

      expect(Gitlab::ExclusiveLease.skip_transaction_check?).to be_nil
    end

    it 'skips the check only while it saves the key', :aggregate_failures do
      skipped_during_save = nil
      allow_next_instance_of(key_class) do |key|
        allow(key).to receive(:save!).and_wrap_original do |original, *args|
          skipped_during_save = Gitlab::ExclusiveLease.skip_transaction_check?
          original.call(*args)
        end
      end

      expect(create(factory)).to be_persisted
      expect(skipped_during_save).to be(true)
      expect(Gitlab::ExclusiveLease.skip_transaction_check?).to be_nil
    end

    it 'restores a skip that was already on when it creates the key', :aggregate_failures do
      Gitlab::ExclusiveLease.skipping_transaction_check do
        expect(create(factory)).to be_persisted
        expect(Gitlab::ExclusiveLease.skip_transaction_check?).to be(true)
      end
    end

    it 'leaves the check on when saving the key raises', :aggregate_failures do
      expect { create(factory, title: nil) }.to raise_error(ActiveRecord::RecordInvalid)

      expect(Gitlab::ExclusiveLease.skip_transaction_check?).to be_nil
    end
  end
end

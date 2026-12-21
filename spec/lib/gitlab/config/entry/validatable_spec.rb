# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Config::Entry::Validatable, feature_category: :pipeline_composition do
  let(:entry) do
    Class.new(Gitlab::Config::Entry::Node) do
      include Gitlab::Config::Entry::Validatable
    end
  end

  describe '.validator' do
    before do
      entry.class_eval do
        attr_accessor :test_attribute

        validations do
          validates :test_attribute, presence: true
        end
      end
    end

    it 'returns validator' do
      expect(entry.validator.superclass)
        .to be Gitlab::Config::Entry::Validator
    end

    it 'returns only one validator to mitigate leaks' do
      expect { entry.validator }.not_to change { entry.validator }
    end

    context 'when validating entry instance' do
      let(:entry_instance) { entry.new('something') }

      context 'when attribute is valid' do
        before do
          entry_instance.test_attribute = 'valid'
        end

        it 'instance of validator is valid' do
          expect(entry.validator.new(entry_instance)).to be_valid
        end
      end

      context 'when attribute is not valid' do
        before do
          entry_instance.test_attribute = nil
        end

        it 'instance of validator is invalid' do
          expect(entry.validator.new(entry_instance)).to be_invalid
        end
      end
    end
  end

  describe '#compose!' do
    let(:entry_instance) { entry.new('something', **metadata) }

    before do
      entry.class_eval do
        attr_accessor :test_attribute

        validations do
          validates :test_attribute, presence: true
        end
      end
    end

    shared_examples 'running the composed pass' do
      it 'validates again with the composed context' do
        expect(entry_instance.validator).to receive(:validate).with(:composed)

        entry_instance.compose!
      end
    end

    context 'without metadata' do
      let(:metadata) { {} }

      it_behaves_like 'running the composed pass'
    end

    context 'when ci_config_skip_unneeded_composed_validation is set' do
      let(:metadata) { { ci_config_skip_unneeded_composed_validation: true } }

      it 'skips the composed pass and keeps the errors of the new pass' do
        expect(entry_instance.validator).not_to receive(:validate)

        entry_instance.compose!

        expect(entry_instance.errors).to contain_exactly(/test attribute can't be blank/)
      end

      context 'when the entry has a composed validation' do
        before do
          entry.class_eval do
            validations do
              validate(on: :composed) { nil }
            end
          end
        end

        it_behaves_like 'running the composed pass'
      end
    end

    context 'when the parent entry has ci_config_skip_unneeded_composed_validation set' do
      let(:parent_entry) do
        Class.new(Gitlab::Config::Entry::Node) do
          include Gitlab::Config::Entry::Configurable
        end
      end

      let(:parent_instance) do
        parent_entry.new({ child: 'something' }, ci_config_skip_unneeded_composed_validation: true)
      end

      before do
        parent_entry.class_exec(entry) do |child_entry|
          entry :child, child_entry
        end
      end

      it 'skips the composed pass of the child entry' do
        expect_next_instance_of(entry.validator) do |validator|
          expect(validator).to receive(:validate).once.with(:new).and_call_original
        end

        parent_instance.compose!

        expect(parent_instance[:child]).to be_a(entry)
      end
    end
  end
end

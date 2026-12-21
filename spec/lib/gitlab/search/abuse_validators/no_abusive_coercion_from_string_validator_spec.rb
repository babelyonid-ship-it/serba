# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Search::AbuseValidators::NoAbusiveCoercionFromStringValidator do
  subject do
    described_class.new({ attributes: { foo: :bar } })
  end

  let(:instance) { Class.new { include ActiveModel::Validations }.new }
  let(:errors) { instance_double(ActiveModel::Errors) }
  let(:attribute) { :attribute }
  let(:validation_msg) { 'abusive coercion from string detected' }
  let(:validate) { subject.validate_each(instance, attribute, attribute_value) }

  using ::RSpec::Parameterized::TableSyntax

  where(:attribute_value, :valid?) do
    ['this is an arry'] | false
    { this: 'is a hash' } | false
    123                     | false
    456.78                  | false
    'now this is a string'  | true
  end

  with_them do
    it 'adds the abusive coercion error unless the value is a string' do
      if valid?
        expect(instance).not_to receive(:errors)
      else
        allow(instance).to receive(:errors).and_return(errors)
        expect(errors).to receive(:add).with(attribute, validation_msg)
      end

      validate
    end
  end
end

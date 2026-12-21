# frozen_string_literal: true

require 'fast_spec_helper'
require 'oj'
require 'tsort'
require_relative Rails.root.join('lib/ci/inputs/builder.rb')

RSpec.describe Ci::Inputs::Builder, feature_category: :pipeline_composition do
  subject(:spec_inputs) { described_class.new(specs) }

  let(:string_input_spec) { { type: 'string', default: 'test' } }
  let(:number_input_spec) { { type: 'number', default: 42 } }
  let(:boolean_input_spec) { { type: 'boolean', default: true } }
  let(:array_input_spec) { { type: 'array', default: ['item1'] } }

  describe '.input_types' do
    it 'returns an array of valid input type names' do
      expect(described_class.input_types).to match_array(%w[string number boolean array])
    end
  end

  describe '#initialize' do
    context 'with valid input specifications' do
      let(:specs) do
        {
          'string_param' => string_input_spec,
          'number_param' => number_input_spec,
          'boolean_param' => boolean_input_spec,
          'array_param' => array_input_spec
        }
      end

      it 'creates inputs without errors' do
        spec_inputs = described_class.new(specs)
        expect(spec_inputs.errors).to be_empty
      end
    end

    context 'with invalid input specification' do
      let(:specs) do
        {
          'invalid_param' => { type: 'invalid_type' }
        }
      end

      it 'adds error message' do
        spec_inputs = described_class.new(specs)
        expect(spec_inputs.errors).to include(
          a_string_matching(/unknown input specification for `invalid_param`/)
        )
      end
    end

    context 'with nil specs' do
      it 'handles nil input without errors' do
        spec_inputs = described_class.new(nil)
        expect(spec_inputs.errors).to be_empty
      end
    end

    context 'with spec is not a hash' do
      let(:specs) { 'this is a string' }

      before do
        stub_const('TranslationStub', Module.new do
          def s_(message, *_args)
            message
          end
        end)

        described_class.include(TranslationStub)
      end

      it 'adds error message about invalid input specification' do
        spec_inputs = described_class.new(specs)
        expect(spec_inputs.errors).to include(
          a_string_matching(/Invalid input specification: expected a hash-like object/)
        )
      end

      it 'returns empty inputs' do
        spec_inputs = described_class.new(specs)
        expect(spec_inputs.all_inputs).to be_empty
      end
    end
  end

  describe '#all_inputs' do
    context 'when inputs exists' do
      let(:specs) do
        {
          'string_param' => string_input_spec,
          'number_param' => number_input_spec,
          'boolean_param' => boolean_input_spec,
          'array_param' => array_input_spec
        }
      end

      it 'returns all inputs' do
        inputs = described_class.new(specs).all_inputs

        expect(inputs.map(&:name)).to eq(specs.keys)
        expect(inputs[0]).to be_an_instance_of(Ci::Inputs::StringInput)
        expect(inputs[0].default).to eq('test')

        expect(inputs[1]).to be_an_instance_of(Ci::Inputs::NumberInput)
        expect(inputs[1].default).to eq(42)

        expect(inputs[2]).to be_an_instance_of(Ci::Inputs::BooleanInput)
        expect(inputs[2].default).to be(true)

        expect(inputs[3]).to be_an_instance_of(Ci::Inputs::ArrayInput)
        expect(inputs[3].default).to eq(['item1'])
      end
    end

    context 'when inputs do not exist' do
      it 'returns empty array' do
        expect(described_class.new(nil).all_inputs).to be_empty
        expect(described_class.new({}).all_inputs).to be_empty
      end
    end
  end

  describe '#input_names' do
    let(:specs) do
      {
        'string_param' => string_input_spec,
        'number_param' => number_input_spec
      }
    end

    it 'returns array of input names' do
      spec_inputs = described_class.new(specs)
      expect(spec_inputs.input_names).to contain_exactly('string_param', 'number_param')
    end
  end

  describe '#validate_input_params!' do
    subject(:validate) { spec_inputs.validate_input_params!(params) }

    let(:spec_inputs) { described_class.new(specs, interpolate_defaults: true) }

    let(:specs) do
      {
        'number_param' => { type: 'number' }
      }
    end

    context 'with valid params as string' do
      let(:params) { { 'number_param' => '123' } }

      it 'does not raise error' do
        validate
        expect(spec_inputs.errors).to be_empty
      end
    end

    context 'with valid params as number' do
      let(:params) { { 'number_param' => 123 } }

      it 'does not raise error' do
        validate
        expect(spec_inputs.errors).to be_empty
      end
    end

    context 'with missing required params' do
      let(:params) { { 'number_param' => nil } }

      it 'adds an error for missing required param' do
        validate
        expect(spec_inputs.errors).to contain_exactly(/required value has not been provided/)
      end
    end

    context 'with invalid param type' do
      let(:params) { { 'number_param' => 'abc' } }

      it 'adds an error for invalid param type' do
        validate
        expect(spec_inputs.errors).to contain_exactly(/provided value is not a number/)
      end
    end

    context 'with rules-based options validation' do
      let(:specs) do
        {
          'cloud_provider' => {
            type: 'string',
            options: %w[aws gcp],
            default: 'aws'
          },
          'instance_type' => {
            type: 'string',
            rules: [
              {
                if: '$[[ inputs.cloud_provider ]] == "aws"',
                options: ['t3.micro', 't3.small']
              },
              {
                if: '$[[ inputs.cloud_provider ]] == "gcp"',
                options: %w[e2-small e2-medium]
              }
            ]
          }
        }
      end

      context 'when value matches resolved options' do
        let(:params) do
          {
            'cloud_provider' => 'aws',
            'instance_type' => 't3.micro'
          }
        end

        it 'does not add validation errors' do
          validate
          expect(spec_inputs.errors).to be_empty
        end
      end

      context 'when value does not match resolved options' do
        let(:params) do
          {
            'cloud_provider' => 'aws',
            'instance_type' => 'e2-small'
          }
        end

        it 'adds validation error for invalid option' do
          validate
          expect(spec_inputs.errors).to include(
            a_string_matching(/e2-small.*cannot be used.*not in the list of allowed options/)
          )
        end
      end

      context 'when dependent value changes the allowed options' do
        let(:params) do
          {
            'cloud_provider' => 'gcp',
            'instance_type' => 'e2-small'
          }
        end

        it 'validates against the correct resolved options' do
          validate
          expect(spec_inputs.errors).to be_empty
        end
      end

      context 'when rules-based input receives empty string' do
        let(:params) do
          {
            'cloud_provider' => 'aws',
            'instance_type' => ''
          }
        end

        let(:specs) do
          {
            'cloud_provider' => {
              type: 'string',
              options: %w[aws gcp],
              default: 'aws'
            },
            'instance_type' => {
              type: 'string',
              rules: [
                {
                  if: '$[[ inputs.cloud_provider ]] == "aws"',
                  options: ['t3.micro', 't3.small'],
                  default: 't3.micro'
                }
              ]
            }
          }
        end

        it 'treats empty string as nil and uses resolved default' do
          result = validate
          expect(spec_inputs.errors).to be_empty
          expect(result['cloud_provider']).to eq('aws')
          expect(result['instance_type']).to eq('t3.micro')
        end
      end
    end

    context 'with boolean false value' do
      let(:specs) do
        {
          'bool_param' => { type: 'boolean', default: true }
        }
      end

      let(:params) { { 'bool_param' => false } }

      it 'treats false as a valid provided value, not as nil' do
        result = validate
        expect(spec_inputs.errors).to be_empty
        expect(result['bool_param']).to be(false)
      end
    end

    context 'with empty string as user input for non-rules-based input' do
      let(:specs) do
        {
          'string_param' => { type: 'string', default: 'default-value' }
        }
      end

      let(:params) { { 'string_param' => '' } }

      it 'treats empty string as a valid provided value (not as nil)' do
        result = validate
        expect(spec_inputs.errors).to be_empty
        expect(result['string_param']).to eq('')
      end
    end

    context 'with empty string as default value' do
      let(:specs) do
        {
          'string_param' => { type: 'string', default: '' }
        }
      end

      context 'when user provides no value' do
        let(:params) { {} }

        it 'uses the empty string default' do
          result = validate
          expect(spec_inputs.errors).to be_empty
          expect(result['string_param']).to eq('')
        end
      end

      context 'when user provides a value' do
        let(:params) { { 'string_param' => 'custom' } }

        it 'uses the provided value' do
          result = validate
          expect(spec_inputs.errors).to be_empty
          expect(result['string_param']).to eq('custom')
        end
      end
    end

    context 'with an interpolated default that is overridden' do
      let(:specs) do
        {
          'env' => { default: 'prod' },
          'job' => { default: '$[[ inputs.env ]]-job', regex: '^[a-z-]+$' }
        }
      end

      let(:params) { { 'env' => 'Prod', 'job' => 'custom-job' } }

      it 'does not validate the unused default', :aggregate_failures do
        result = validate
        expect(spec_inputs.errors).to be_empty
        expect(result['job']).to eq('custom-job')
      end
    end

    context 'with an interpolated default and a regex' do
      let(:specs) do
        {
          'env' => { default: 'prod' },
          'job' => { default: '$[[ inputs.env ]]-job', regex: '^[a-z-]+$' }
        }
      end

      context 'when the interpolated default matches the regex' do
        let(:params) { {} }

        it 'accepts the default' do
          validate

          expect(spec_inputs.errors).to be_empty
        end
      end

      context 'when the interpolated default does not match the regex' do
        let(:params) { { 'env' => 'Prod' } }

        it 'reports the invalid default' do
          validate

          expect(spec_inputs.errors).to contain_exactly(
            '`job` input: default value does not match required RegEx pattern'
          )
        end
      end
    end

    context 'with an interpolated default that is not in the options' do
      let(:specs) do
        {
          'env' => { default: 'prod' },
          'job' => { default: '$[[ inputs.env ]]-job', options: %w[prod-job dev-job] }
        }
      end

      let(:params) { { 'env' => 'staging' } }

      it 'reports the invalid default' do
        validate

        expect(spec_inputs.errors).to contain_exactly(
          '`job` input: `staging-job` cannot be used because it is not in the list of allowed options'
        )
      end
    end

    context 'with typed inputs whose default is another input' do
      let(:specs) do
        {
          'base' => { type: 'number', default: 3 },
          'replicas' => { type: 'number', default: '$[[ inputs.base ]]' },
          'enabled' => { type: 'boolean', default: true },
          'deploy' => { type: 'boolean', default: '$[[ inputs.enabled ]]' }
        }
      end

      let(:params) { { 'base' => 5, 'enabled' => false } }

      it 'passes type validation with the referenced values', :aggregate_failures do
        result = validate

        expect(spec_inputs.errors).to be_empty
        expect(result).to include('replicas' => 5, 'deploy' => false)
      end
    end

    context 'with a static rule default when another rule default is interpolated' do
      let(:specs) do
        {
          'env' => { default: 'prod' },
          'job' => {
            regex: '^[a-z-]+$',
            rules: [{ if: '$[[ inputs.env ]] == "prod"', default: '$[[ inputs.env ]]-job' }, { default: 'BAD' }]
          }
        }
      end

      let(:params) { { 'env' => 'dev', 'job' => 'custom-job' } }

      it 'still validates the static default' do
        validate

        expect(spec_inputs.errors).to contain_exactly(
          '`job` input: default value does not match required RegEx pattern'
        )
      end
    end
  end

  describe '#to_params' do
    let(:specs) do
      {
        'string_param' => string_input_spec,
        'number_param' => number_input_spec
      }
    end

    let(:spec_inputs) { described_class.new(specs, interpolate_defaults: true) }

    context 'with provided params' do
      let(:params) do
        {
          'string_param' => 'custom_value',
          'number_param' => 100
        }
      end

      it 'returns hash with actual values' do
        expect(spec_inputs.to_params(params)).to eq(
          'string_param' => 'custom_value',
          'number_param' => 100
        )
      end
    end

    context 'with missing params' do
      let(:params) do
        { 'number_param' => 100 }
      end

      it 'returns hash with default values' do
        expect(spec_inputs.to_params(params)).to eq(
          'string_param' => 'test',
          'number_param' => 100
        )
      end
    end

    context 'with rules-based defaults' do
      let(:specs) do
        {
          'cloud_provider' => {
            type: 'string',
            options: %w[aws gcp],
            default: 'aws'
          },
          'instance_type' => {
            type: 'string',
            rules: [
              {
                if: '$[[ inputs.cloud_provider ]] == "aws"',
                options: ['t3.micro', 't3.small'],
                default: 't3.micro'
              },
              {
                if: '$[[ inputs.cloud_provider ]] == "gcp"',
                options: %w[e2-small e2-medium],
                default: 'e2-small'
              }
            ]
          }
        }
      end

      context 'when using default values' do
        let(:params) { {} }

        it 'returns resolved defaults based on dependencies' do
          expect(spec_inputs.to_params(params)).to eq(
            'cloud_provider' => 'aws',
            'instance_type' => 't3.micro'
          )
        end
      end

      context 'when changing dependent input' do
        let(:params) { { 'cloud_provider' => 'gcp' } }

        it 'returns resolved default for the new value' do
          expect(spec_inputs.to_params(params)).to eq(
            'cloud_provider' => 'gcp',
            'instance_type' => 'e2-small'
          )
        end
      end

      context 'with chained dependencies' do
        let(:specs) do
          {
            'env' => { type: 'string', default: 'prod' },
            'region' => {
              type: 'string',
              rules: [
                { if: '$[[ inputs.env ]] == "prod"', default: 'us-east-1' }
              ]
            },
            'az' => {
              type: 'string',
              rules: [
                { if: '$[[ inputs.region ]] == "us-east-1"', default: 'us-east-1a' }
              ]
            }
          }
        end

        it 'resolves chain of dependencies' do
          expect(spec_inputs.to_params({})).to eq(
            'env' => 'prod',
            'region' => 'us-east-1',
            'az' => 'us-east-1a'
          )
        end
      end
    end

    context 'when a default interpolates another input' do
      let(:specs) do
        {
          'stage' => { default: 'test' },
          'job' => { default: '$[[ inputs.stage ]]-job' }
        }
      end

      context 'when neither input is provided' do
        it 'derives the default from the referenced input default' do
          expect(spec_inputs.to_params({})).to eq(
            'stage' => 'test',
            'job' => 'test-job'
          )
        end
      end

      context 'when the referenced input is overridden' do
        it 'derives the default from the provided value' do
          expect(spec_inputs.to_params({ 'stage' => 'deploy' })).to eq(
            'stage' => 'deploy',
            'job' => 'deploy-job'
          )
        end
      end

      context 'when the interpolating input is overridden' do
        it 'uses the provided value and ignores the default' do
          expect(spec_inputs.to_params({ 'job' => 'custom-job' })).to eq(
            'stage' => 'test',
            'job' => 'custom-job'
          )
        end
      end

      context 'when the reference is chained across several inputs' do
        let(:specs) do
          {
            'a' => { default: 'x' },
            'b' => { default: '$[[ inputs.a ]]-b' },
            'c' => { default: '$[[ inputs.b ]]-c' }
          }
        end

        it 'resolves the whole chain' do
          expect(spec_inputs.to_params({})).to eq(
            'a' => 'x',
            'b' => 'x-b',
            'c' => 'x-b-c'
          )
        end
      end

      context 'when a non-string input is referenced' do
        let(:specs) do
          {
            'count' => { type: 'number', default: 3 },
            'label' => { default: 'items-$[[ inputs.count ]]' }
          }
        end

        it 'interpolates the referenced value into the string' do
          expect(spec_inputs.to_params({})).to eq(
            'count' => 3,
            'label' => 'items-3'
          )
        end
      end
    end

    context 'when a default references an input declared after it' do
      let(:specs) do
        {
          'job' => { default: '$[[ inputs.stage ]]-job' },
          'stage' => { default: 'test' }
        }
      end

      it 'resolves the forward reference', :aggregate_failures do
        spec_inputs.validate_input_params!({})

        expect(spec_inputs.errors).to be_empty
        expect(spec_inputs.to_params({})).to eq(
          'job' => 'test-job',
          'stage' => 'test'
        )
      end
    end

    context 'when a default falls back to an input declared after it' do
      let(:specs) do
        {
          'image' => { default: '$[[ inputs.tag | default(inputs.version) ]]' },
          'tag' => { default: '' },
          'version' => { default: '1.0' }
        }
      end

      it 'resolves the fallback input', :aggregate_failures do
        spec_inputs.validate_input_params!({})

        expect(spec_inputs.errors).to be_empty
        expect(spec_inputs.to_params({})).to include('image' => '1.0')
        expect(spec_inputs.to_params({ 'tag' => 'v2' })).to include('image' => 'v2')
      end
    end

    context 'when a chain of defaults is declared in reverse order' do
      let(:specs) do
        {
          'c' => { default: '$[[ inputs.b ]]-c' },
          'b' => { default: '$[[ inputs.a ]]-b' },
          'a' => { default: 'x' }
        }
      end

      it 'resolves each default from its dependencies' do
        expect(spec_inputs.to_params({})).to eq(
          'a' => 'x',
          'b' => 'x-b',
          'c' => 'x-b-c'
        )
      end
    end

    context 'when a rule references an input declared after it' do
      let(:specs) do
        {
          'region' => {
            rules: [{ if: '$[[ inputs.env ]] == "prod"', default: 'us-east-1' }]
          },
          'env' => { default: 'prod' }
        }
      end

      it 'resolves the forward reference' do
        expect(spec_inputs.to_params({})).to eq(
          'env' => 'prod',
          'region' => 'us-east-1'
        )
      end
    end

    context 'when a rule default interpolates another input' do
      let(:specs) do
        {
          'region' => {
            rules: [
              { if: '$[[ inputs.env ]] == "prod"', default: '$[[ inputs.env ]]-east' },
              { default: 'dev-west' }
            ]
          },
          'env' => { default: 'prod' }
        }
      end

      it 'derives the default from the referenced input' do
        expect(spec_inputs.to_params({})).to eq(
          'env' => 'prod',
          'region' => 'prod-east'
        )
      end

      context 'when the rule does not match' do
        it 'uses the fallback default' do
          expect(spec_inputs.to_params({ 'env' => 'staging' })).to eq(
            'env' => 'staging',
            'region' => 'dev-west'
          )
        end
      end
    end

    context 'when rules read each other in a loop' do
      let(:specs) do
        {
          'env' => { rules: [{ if: '$[[ inputs.region ]] == "us"', default: 'prod' }, { default: 'dev' }] },
          'region' => { rules: [{ if: '$[[ inputs.env ]] == "prod"', default: 'us' }, { default: 'eu' }] }
        }
      end

      it 'reports only the cycle and skips resolving the inputs', :aggregate_failures do
        expect(spec_inputs.to_params({})).to eq('env' => nil, 'region' => nil)
        expect(spec_inputs.errors).to contain_exactly(
          'circular dependency detected between inputs: topological sort failed: ["env", "region"]'
        )
      end
    end

    context 'when defaults form a circular dependency' do
      let(:specs) do
        {
          'job' => { default: '$[[ inputs.stage ]]-job' },
          'stage' => { default: '$[[ inputs.job ]]-stage' }
        }
      end

      it 'reports only the cycle and skips resolving the inputs', :aggregate_failures do
        expect(spec_inputs.to_params({})).to eq('job' => nil, 'stage' => nil)
        expect(spec_inputs.errors).to contain_exactly(
          'circular dependency detected between inputs: topological sort failed: ["job", "stage"]'
        )
      end
    end

    context 'when a default references its own input' do
      let(:specs) do
        {
          'job' => { default: '$[[ inputs.job ]]-job' }
        }
      end

      it 'reports only the cycle and skips resolving the input', :aggregate_failures do
        expect(spec_inputs.to_params({})).to eq('job' => nil)
        expect(spec_inputs.errors).to contain_exactly(
          'circular dependency detected between inputs: self-dependency: job'
        )
      end
    end

    context 'when default interpolation is not requested' do
      let(:spec_inputs) { described_class.new(specs) }
      let(:specs) do
        {
          'job' => { default: '$[[ inputs.stage ]]-job' },
          'stage' => { default: 'test' }
        }
      end

      it 'keeps the default uninterpolated and resolves in declaration order', :aggregate_failures do
        spec_inputs.all_inputs.each { |input| expect(input).not_to receive(:dependencies) }

        spec_inputs.validate_input_params!({})

        expect(spec_inputs.errors).to be_empty
        expect(spec_inputs.to_params({})).to eq(
          'job' => '$[[ inputs.stage ]]-job',
          'stage' => 'test'
        )
      end
    end

    context 'when an array default references another input' do
      let(:specs) do
        {
          'base' => { default: 'src' },
          'paths' => { type: 'array', default: ['$[[ inputs.base ]]/a', 'b'] }
        }
      end

      it 'keeps the array default uninterpolated', :aggregate_failures do
        spec_inputs.validate_input_params!({})

        expect(spec_inputs.errors).to be_empty
        expect(spec_inputs.to_params({})).to eq(
          'base' => 'src',
          'paths' => ['$[[ inputs.base ]]/a', 'b']
        )
      end
    end

    context 'when a default references only a context other than inputs' do
      let(:specs) do
        { 'image' => { default: 'registry.example.com/tool:$[[ component.version ]]' } }
      end

      it 'keeps the default uninterpolated, as when the flag is disabled', :aggregate_failures do
        spec_inputs.validate_input_params!({})

        expect(spec_inputs.errors).to be_empty
        expect(spec_inputs.to_params({})).to eq(
          'image' => 'registry.example.com/tool:$[[ component.version ]]'
        )
      end

      it 'accepts an overriding value', :aggregate_failures do
        params = { 'image' => 'registry.example.com/tool:1.2.0' }

        spec_inputs.validate_input_params!(params)

        expect(spec_inputs.errors).to be_empty
        expect(spec_inputs.to_params(params)).to eq(params)
      end
    end

    context 'when a default references both inputs and another context' do
      let(:specs) do
        {
          'registry' => { default: 'registry.example.com' },
          'image' => { default: '$[[ inputs.registry ]]/tool:$[[ component.version ]]' }
        }
      end

      it 'reports an error when the default is used' do
        spec_inputs.validate_input_params!({})

        expect(spec_inputs.errors).to contain_exactly(
          a_string_matching(
            /`image` input: unable to interpolate default value.*unknown interpolation provided: `component`/m
          )
        )
      end

      it 'accepts an overriding value' do
        params = { 'image' => 'registry.example.com/tool:1.2.0' }

        spec_inputs.validate_input_params!(params)

        expect(spec_inputs.errors).to be_empty
      end
    end

    context 'when a default references an undefined input' do
      let(:specs) do
        {
          'job' => { default: '$[[ inputs.stage ]]-job' }
        }
      end

      it 'reports a single, actionable error' do
        spec_inputs.validate_input_params!({})
        spec_inputs.to_params({})

        expect(spec_inputs.errors).to contain_exactly(
          a_string_matching(
            /`job` input: unable to interpolate default value.*unknown interpolation provided: `stage`/m
          )
        )
      end
    end

    context 'when an unreferenced input value is a deeply nested hash' do
      let(:specs) do
        {
          'stage' => { default: 'test' },
          'job' => { default: '$[[ inputs.stage ]]-job' },
          'config' => { default: 'none' }
        }
      end

      let(:params) { { 'config' => { 'a' => { 'b' => 'c' } } } }

      it 'interpolates the default', :aggregate_failures do
        spec_inputs.validate_input_params!(params)

        expect(spec_inputs.errors).to be_empty
        expect(spec_inputs.to_params(params)['job']).to eq('test-job')
      end
    end

    context 'when a referenced input value is a deeply nested hash' do
      let(:specs) do
        {
          'count' => { type: 'number', default: 1 },
          'label' => { default: 'items-$[[ inputs.count ]]' }
        }
      end

      let(:params) { { 'count' => { 'a' => { 'b' => 'c' } } } }

      it 'reports an error instead of raising' do
        spec_inputs.validate_input_params!(params)

        expect(spec_inputs.errors).to include(
          a_string_matching(/`label` input: unable to interpolate default value/)
        )
      end
    end

    context 'when an interpolated default is exactly at the size limit' do
      let(:specs) do
        {
          'a' => { default: 'x' * 10.kilobytes },
          'b' => { default: '$[[ inputs.a ]]' }
        }
      end

      it 'accepts the value', :aggregate_failures do
        spec_inputs.validate_input_params!({})

        expect(spec_inputs.errors).to be_empty
        expect(spec_inputs.to_params({})['b'].bytesize).to eq(10.kilobytes)
      end
    end

    context 'when an interpolated default exceeds the size limit' do
      let(:specs) do
        {
          'a' => { default: 'x' * 6.kilobytes },
          'b' => { default: '$[[ inputs.a ]]$[[ inputs.a ]]' }
        }
      end

      it 'reports an error without building the value' do
        expect(Gitlab::Ci::Config::Interpolation::Template).not_to receive(:new)

        spec_inputs.validate_input_params!({})

        expect(spec_inputs.errors).to contain_exactly(
          "`b` input: interpolated default value exceeds the maximum size of #{10.kilobytes} bytes"
        )
      end
    end

    context 'when a function grows an interpolated default beyond the size limit' do
      let(:specs) do
        {
          'a' => { default: "'" * 6.kilobytes },
          'b' => { default: '$[[ inputs.a | posix_escape ]]' }
        }
      end

      it 'reports an error' do
        spec_inputs.validate_input_params!({})

        expect(spec_inputs.errors).to contain_exactly(
          "`b` input: interpolated default value exceeds the maximum size of #{10.kilobytes} bytes"
        )
      end
    end

    context 'when chained defaults grow exponentially' do
      let(:specs) do
        (1..30).each_with_object({ 'i0' => { default: 'x' } }) do |index, specs|
          specs["i#{index}"] = { default: "$[[ inputs.i#{index - 1} ]]$[[ inputs.i#{index - 1} ]]" }
        end
      end

      it 'stops the growth at the size limit', :aggregate_failures do
        spec_inputs.validate_input_params!({})
        params = spec_inputs.to_params({})

        expect(spec_inputs.errors).to contain_exactly(
          "`i14` input: interpolated default value exceeds the maximum size of #{10.kilobytes} bytes"
        )
        expect(params.values.sum { |value| value.to_s.bytesize }).to be <= 20.kilobytes
      end
    end

    context 'when interpolated defaults exceed the total size limit' do
      let(:specs) do
        {
          'a' => { default: 'abcdef' },
          'b' => { default: '$[[ inputs.a ]]' },
          'c' => { default: '$[[ inputs.a ]]' },
          'd' => { default: '$[[ inputs.a ]]' }
        }
      end

      before do
        stub_const("#{described_class}::MAX_INTERPOLATED_DEFAULTS_BYTESIZE", 10)
      end

      it 'reports a single error and leaves the remaining inputs unresolved', :aggregate_failures do
        spec_inputs.validate_input_params!({})
        params = spec_inputs.to_params({})

        expect(spec_inputs.errors).to contain_exactly(described_class::INTERPOLATED_DEFAULTS_TOO_LARGE_ERROR)
        expect(params).to eq('a' => 'abcdef', 'b' => 'abcdef', 'c' => 'abcdef', 'd' => nil)
      end

      context 'when values are passed for the interpolated inputs' do
        let(:values) { { 'b' => 'b' * 10, 'c' => 'c' * 10, 'd' => 'd' * 10 } }

        it 'does not count them towards the total size', :aggregate_failures do
          spec_inputs.validate_input_params!(values)
          params = spec_inputs.to_params(values)

          expect(spec_inputs.errors).to be_empty
          expect(params).to eq('a' => 'abcdef', **values)
        end
      end
    end
  end
end

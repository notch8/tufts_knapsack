# frozen_string_literal: true

require 'rails_helper'
require 'opentelemetry/sdk'
require HykuKnapsack::Engine.root.join('lib', 'hyku_knapsack', 'json_log_formatter').to_s

RSpec.describe HykuKnapsack::JsonLogFormatter do
  let(:io) { StringIO.new }
  let(:logger) { ActiveSupport::TaggedLogging.new(Logger.new(io)).tap { |l| l.formatter = described_class.new } }
  let(:lines) { io.string.lines.map { |line| JSON.parse(line) } }

  it 'writes one JSON object per line with time, level and message' do
    logger.warn("two\nlines")
    expect(lines.size).to eq 1
    expect(lines.first).to include('level' => 'warn', 'message' => "two\nlines")
    expect(Time.iso8601(lines.first['time'])).to be_within(5).of(Time.current)
  end

  it 'puts tags in their own field instead of the message' do
    logger.tagged('req-1') { logger.info('hi') }
    expect(lines.first).to include('tags' => ['req-1'], 'message' => 'hi')
  end

  it 'merges hash messages into the line' do
    logger.info(method: 'GET', status: 200)
    expect(lines.first).to include('method' => 'GET', 'status' => 200)
    expect(lines.first).not_to have_key('message')
  end

  it 'includes the progname and describes exceptions' do
    logger.error('job') { RuntimeError.new('boom') }
    expect(lines.first).to include('progname' => 'job', 'message' => start_with('boom (RuntimeError)'))
  end

  it 'adds the active trace and span' do
    tracer = OpenTelemetry::SDK::Trace::TracerProvider.new.tracer('spec')
    tracer.in_span('request') do |span|
      logger.info('in a span')
      expect(lines.first).to include('trace_id' => span.context.hex_trace_id, 'span_id' => span.context.hex_span_id)
    end
  end

  it 'leaves out trace fields outside a span' do
    logger.info('no span')
    expect(lines.first.keys).not_to include('trace_id', 'span_id')
  end
end

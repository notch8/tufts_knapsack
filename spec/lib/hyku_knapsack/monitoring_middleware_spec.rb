# frozen_string_literal: true

require 'rails_helper'

RSpec.describe HykuKnapsack::MonitoringMiddleware do
  let(:middleware) { described_class.new(->(_env) { [200, {}, ['downstream']] }) }
  let(:puma_stats) { { backlog: 2, running: 5, pool_capacity: 0, max_threads: 5, requests_count: 99 } }
  let(:queued) { class_double(GoodJob::Job, pick: [3, 90.seconds.ago]) }

  before do
    allow(Puma).to receive(:stats_hash).and_return(puma_stats)
    allow(GoodJob::Job).to receive(:queued).and_return(queued)
  end

  def get(path, method: 'GET')
    middleware.call(Rack::MockRequest.env_for(path, method:))
  end

  def metrics
    get(described_class::PATH).last.join
  end

  it 'passes other paths and methods through to the app' do
    expect(get('/catalog').last).to eq ['downstream']
    expect(get(described_class::PATH, method: 'POST').last).to eq ['downstream']
  end

  it 'reports Puma stats as Prometheus gauges' do
    status, headers, = get(described_class::PATH)

    expect(status).to eq 200
    expect(headers['content-type']).to eq 'text/plain; version=0.0.4'
    expect(metrics).to include("# TYPE puma_backlog gauge\npuma_backlog 2\n", "puma_pool_capacity 0\n", "puma_max_threads 5\n")
  end

  it 'skips stats Puma does not report' do
    allow(Puma).to receive(:stats_hash).and_return(backlog: 0)

    expect(metrics).to include 'puma_backlog 0'
    expect(metrics).not_to include 'puma_pool_capacity'
  end

  it 'still reports jobs when Puma has not registered its stats' do
    allow(Puma).to receive(:stats_hash).and_raise(NoMethodError)

    expect(get(described_class::PATH).first).to eq 200
    expect(metrics).to include "good_job_queued_jobs 3\n"
    expect(metrics).not_to include 'puma_'
  end

  it 'reports how many jobs are waiting and for how long' do
    expect(metrics).to include "good_job_queued_jobs 3\n"
    expect(metrics[/^good_job_queue_latency_seconds (.+)$/, 1].to_f).to be_within(5).of(90)
  end

  it 'reports zero latency when no job is waiting' do
    allow(queued).to receive(:pick).and_return([0, nil])

    expect(metrics).to include("good_job_queued_jobs 0\n", "good_job_queue_latency_seconds 0\n")
  end

  it 'still reports Puma stats when the database is unavailable' do
    allow(queued).to receive(:pick).and_raise(ActiveRecord::ConnectionTimeoutError)

    expect(metrics).to include 'puma_backlog 2'
    expect(metrics).not_to include 'good_job'
  end
end

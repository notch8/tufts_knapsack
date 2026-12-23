# frozen_string_literal: true

require 'aws-sdk-s3'
require 'socket'
require_relative 'spec_helper'

RSpec.describe Migration::Fill do
  let(:root) { Dir.mktmpdir }
  let(:objects) do
    { 'derivatives/ab/12/cd-thumbnail.jpeg' => 'jpeg', 'derivatives/ab/12/cd-mp3.mp3' => 'mp3',
      'derivatives/ab/12/cd-pdf_page_1.jpg' => 'page', 'derivatives/ab/12/cde-thumbnail.jpeg' => 'other' }
  end
  let(:server) { TCPServer.new('127.0.0.1', 0) }
  let(:client) do
    Aws::S3::Client.new(stub_responses: true).tap do |s3|
      s3.stub_responses(:list_objects_v2, lambda { |context|
        keys = objects.keys.select { |key| key.start_with?(context.params[:prefix]) }
        { contents: keys.map { |key| { key:, size: objects[key].bytesize } } }
      })
    end
  end

  before do
    serve
    presigner = instance_double(Aws::S3::Presigner)
    allow(presigner).to receive(:presigned_url) { |_, key:, **| "http://127.0.0.1:#{server.addr[1]}/#{key}" }
    allow(Aws::S3::Presigner).to receive(:new).and_return(presigner)
  end

  after do
    server.close
    FileUtils.rm_rf(root)
  end

  def serve
    Thread.new do
      loop do
        socket = server.accept
        key = socket.gets.split[1].delete_prefix('/')
        nil until socket.gets == "\r\n"
        body = objects[key] unless @fail_mp3 && key.end_with?('mp3.mp3')
        status = body ? '200 OK' : '404 Not Found'
        socket.write("HTTP/1.1 #{status}\r\nContent-Length: #{body.to_s.bytesize}\r\nConnection: close\r\n\r\n#{body}")
        socket.close
      end
    rescue IOError
      nil
    end
  end

  def run(ids, dry_run: false)
    described_class.new(client:, from: 's3://drop/derivatives/', app: ['env', "HYRAX_DERIVATIVES_PATH=#{root}"],
                        dry_run:).run(ids)
  end

  it "lays out a file set's derivatives the way Hyrax does" do
    expect(described_class.pairtree('9593tv123')).to eq '95/93/tv/12/3'
  end

  it "fills each file set's thumbnail and service files at Hyrax's paths, and lists file sets with nothing" do
    fill = run(%w[ab12cd zz99])

    expect(fill.filled).to contain_exactly('ab/12/cd-thumbnail.jpeg', 'ab/12/cd-mp3.mp3')
    expect(fill.nothing).to eq ['zz99']
    expect(File.read(File.join(root, 'ab/12/cd-thumbnail.jpeg'))).to eq 'jpeg'
    expect(Dir.glob("#{root}/**/*").count { |path| File.file?(path) }).to eq 2
  end

  it 'leaves what is already there, and fills nothing on a dry run' do
    run(%w[ab12cd])
    File.delete(File.join(root, 'ab/12/cd-mp3.mp3'))

    fill = run(%w[ab12cd], dry_run: true)

    expect(fill.present).to eq ['ab/12/cd-thumbnail.jpeg']
    expect(fill.filled).to eq ['ab/12/cd-mp3.mp3']
    expect(File.exist?(File.join(root, 'ab/12/cd-mp3.mp3'))).to be false
    expect(fill.to_s).to start_with('To fill: 1')
  end

  it 'reports a file the download could not get, and leaves no partial file' do
    @fail_mp3 = true

    fill = run(%w[ab12cd])

    expect(fill.failed).to eq ['ab/12/cd-mp3.mp3 (HTTP 404)']
    expect(fill).not_to be_ok
    expect(Dir.glob("#{root}/**/*.part")).to be_empty
  end

  it 'reports every file of a slice as failed when the container cannot run' do
    fill = described_class.new(client:, from: 's3://drop/derivatives', app: ['false']).run(%w[ab12cd])

    expect(fill.failed.size).to eq 2
  end

  it 'runs a batch per BATCH_BYTES, so large videos are not downloaded in one run' do
    stub_const("#{described_class}::BATCH_BYTES", 4)
    allow(Open3).to receive(:popen3).and_call_original

    fill = run(%w[ab12cd])

    expect(Open3).to have_received(:popen3).twice
    expect(fill.filled).to contain_exactly('ab/12/cd-thumbnail.jpeg', 'ab/12/cd-mp3.mp3')
  end

  it 'retries a run that hangs, then reports its files as failed' do
    stub_const("#{described_class}::TIMEOUT", 0.2)
    stub_const("#{described_class}::ATTEMPTS", 2)
    allow(Open3).to receive(:popen3).and_call_original

    fill = described_class.new(client:, from: 's3://drop/derivatives', app: ['sh', '-c', 'exec sleep 5']).run(%w[ab12cd])

    expect(Open3).to have_received(:popen3).twice
    expect(fill.failed).to all(include('ran past 0.2s 2 times'))
    expect(fill.failed.size).to eq 2
  end

  it 'downloads inside the web container of a cluster deployment' do
    expect(described_class.app('ctx/ns/web'))
      .to eq %w[kubectl --context ctx -n ns exec -i deploy/web -c hyrax --]
  end
end

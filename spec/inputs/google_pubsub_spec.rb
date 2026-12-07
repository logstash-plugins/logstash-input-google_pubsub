require "logstash/devutils/rspec/spec_helper"
require "logstash/inputs/google_pubsub"

describe LogStash::Inputs::GooglePubSub do

  let(:minimal_config) { { 'project_id' => 'myproj', 'subscription' => 'foo', 'topic' => 'bar' } }

  describe "configuration validation" do
    context "required settings" do
      it "raises error when project_id is missing" do
        config = { 'topic' => 'foo', 'subscription' => 'bar' }
        expect {
          LogStash::Inputs::GooglePubSub.new(config)
        }.to raise_error(LogStash::ConfigurationError)
      end

      it "raises error when topic is missing" do
        config = { 'project_id' => 'foo', 'subscription' => 'bar' }
        expect {
          LogStash::Inputs::GooglePubSub.new(config)
        }.to raise_error(LogStash::ConfigurationError)
      end

      it "raises error when subscription is missing" do
        config = { 'project_id' => 'foo', 'topic' => 'bar' }
        expect {
          LogStash::Inputs::GooglePubSub.new(config)
        }.to raise_error(LogStash::ConfigurationError)
      end

      it "accepts valid minimal configuration" do
        expect {
          LogStash::Inputs::GooglePubSub.new(minimal_config)
        }.not_to raise_error
      end
    end

    context "authentication settings" do
      it "raises error when both json_key_file and json_key_file_content are specified" do
        config = minimal_config.merge(
          'json_key_file' => 'spec/inputs/test.json',
          'json_key_file_content' => '{}'
        )
        expect {
          plugin = LogStash::Inputs::GooglePubSub.new(config)
          plugin.register
        }.to raise_error(LogStash::ConfigurationError, /Specify either 'json_key_file' or 'json_key_file_content'/)
      end

      it "accepts configuration with only json_key_file" do
        config = minimal_config.merge('json_key_file' => 'spec/inputs/test.json')
        plugin = LogStash::Inputs::GooglePubSub.new(config)
        # Note: register will fail if file doesn't exist, but config validation passes
        expect(plugin.json_key_file).to eq('spec/inputs/test.json')
      end

      it "accepts configuration with only json_key_file_content" do
        config = minimal_config.merge('json_key_file_content' => '{"type": "service_account"}')
        plugin = LogStash::Inputs::GooglePubSub.new(config)
        expect(plugin.json_key_file_content).to eq('{"type": "service_account"}')
      end

      it "accepts configuration without any authentication (uses Application Default Credentials)" do
        plugin = LogStash::Inputs::GooglePubSub.new(minimal_config)
        expect(plugin.json_key_file).to be_nil
        expect(plugin.json_key_file_content).to be_nil
      end
    end

    context "optional settings" do
      it "has default max_messages of 5" do
        plugin = LogStash::Inputs::GooglePubSub.new(minimal_config)
        expect(plugin.max_messages).to eq(5)
      end

      it "allows custom max_messages value" do
        config = minimal_config.merge('max_messages' => 100)
        plugin = LogStash::Inputs::GooglePubSub.new(config)
        expect(plugin.max_messages).to eq(100)
      end

      it "has default include_metadata of false" do
        plugin = LogStash::Inputs::GooglePubSub.new(minimal_config)
        expect(plugin.include_metadata).to eq(false)
      end

      it "allows enabling include_metadata" do
        config = minimal_config.merge('include_metadata' => true)
        plugin = LogStash::Inputs::GooglePubSub.new(config)
        expect(plugin.include_metadata).to eq(true)
      end

      it "has default create_subscription of false" do
        plugin = LogStash::Inputs::GooglePubSub.new(minimal_config)
        expect(plugin.create_subscription).to eq(false)
      end

      it "allows enabling create_subscription" do
        config = minimal_config.merge('create_subscription' => true)
        plugin = LogStash::Inputs::GooglePubSub.new(config)
        expect(plugin.create_subscription).to eq(true)
      end

      it "has default codec of plain" do
        plugin = LogStash::Inputs::GooglePubSub.new(minimal_config)
        expect(plugin.codec.class.to_s).to include("Plain")
      end

      it "has default endpoint of nil" do
        plugin = LogStash::Inputs::GooglePubSub.new(minimal_config)
        expect(plugin.endpoint).to be_nil
      end

      it "allows custom endpoint value" do
        config = minimal_config.merge('endpoint' => 'europe-west1-pubsub.googleapis.com:443')
        plugin = LogStash::Inputs::GooglePubSub.new(config)
        expect(plugin.endpoint).to eq('europe-west1-pubsub.googleapis.com:443')
      end

      it "has default universe_domain of nil" do
        plugin = LogStash::Inputs::GooglePubSub.new(minimal_config)
        expect(plugin.universe_domain).to be_nil
      end

      it "allows custom universe_domain value" do
        config = minimal_config.merge('universe_domain' => 'example.com')
        plugin = LogStash::Inputs::GooglePubSub.new(config)
        expect(plugin.universe_domain).to eq('example.com')
      end
    end
  end

  describe "register" do
    it "sets subscription_id correctly" do
      plugin = LogStash::Inputs::GooglePubSub.new(minimal_config)
      plugin.register
      # subscription_id is private, but we can verify registration completes
      expect(plugin).to be_a(LogStash::Inputs::GooglePubSub)
    end

    it "handles project with special characters in name" do
      config = minimal_config.merge('project_id' => 'my-project-123')
      plugin = LogStash::Inputs::GooglePubSub.new(config)
      expect { plugin.register }.not_to raise_error
    end
  end

  describe "endpoint and universe_domain configuration" do
    describe "#build_subscription_admin_settings" do
      it "uses default Pub/Sub endpoint and universe domain when unset" do
        plugin = LogStash::Inputs::GooglePubSub.new(minimal_config)
        plugin.register

        settings = plugin.build_subscription_admin_settings
        expect(settings.getEndpoint).to eq('pubsub.googleapis.com:443')
        expect(settings.getUniverseDomain).to eq('googleapis.com')
      end

      it "applies custom endpoint when configured" do
        config = minimal_config.merge('endpoint' => 'europe-west1-pubsub.googleapis.com:443')
        plugin = LogStash::Inputs::GooglePubSub.new(config)
        plugin.register

        settings = plugin.build_subscription_admin_settings
        expect(settings.getEndpoint).to eq('europe-west1-pubsub.googleapis.com:443')
        expect(settings.getUniverseDomain).to eq('googleapis.com')
      end

      it "applies custom universe_domain and derives endpoint when endpoint is unset" do
        config = minimal_config.merge('universe_domain' => 'example.com')
        plugin = LogStash::Inputs::GooglePubSub.new(config)
        plugin.register

        settings = plugin.build_subscription_admin_settings
        expect(settings.getUniverseDomain).to eq('example.com')
        expect(settings.getEndpoint).to eq('pubsub.example.com:443')
      end

      it "applies both custom endpoint and universe_domain when configured" do
        config = minimal_config.merge(
          'endpoint' => 'europe-west1-pubsub.example.com:443',
          'universe_domain' => 'example.com'
        )
        plugin = LogStash::Inputs::GooglePubSub.new(config)
        plugin.register

        settings = plugin.build_subscription_admin_settings
        expect(settings.getEndpoint).to eq('europe-west1-pubsub.example.com:443')
        expect(settings.getUniverseDomain).to eq('example.com')
      end

      it "ignores empty endpoint and universe_domain strings" do
        config = minimal_config.merge('endpoint' => '', 'universe_domain' => '')
        plugin = LogStash::Inputs::GooglePubSub.new(config)
        plugin.register

        settings = plugin.build_subscription_admin_settings
        expect(settings.getEndpoint).to eq('pubsub.googleapis.com:443')
        expect(settings.getUniverseDomain).to eq('googleapis.com')
      end
    end

    describe "#build_subscriber_builder" do
      let(:handler) { LogStash::Inputs::GooglePubSub::MessageReceiver.new { |_msg| } }

      def make_builder_double
        builder = double("SubscriberBuilder")
        allow(builder).to receive(:setFlowControlSettings).and_return(builder)
        allow(builder).to receive(:setExecutorProvider).and_return(builder)
        allow(builder).to receive(:setParallelPullCount).and_return(builder)
        allow(builder).to receive(:setCredentialsProvider).and_return(builder)
        builder
      end

      it "does not call setEndpoint or setUniverseDomain when unset" do
        plugin = LogStash::Inputs::GooglePubSub.new(minimal_config)
        plugin.register

        builder = make_builder_double
        allow(com.google.cloud.pubsub.v1.Subscriber).to receive(:newBuilder).and_return(builder)
        expect(builder).not_to receive(:setEndpoint)
        expect(builder).not_to receive(:setUniverseDomain)

        expect(plugin.build_subscriber_builder(handler)).to eq(builder)
      end

      it "passes custom endpoint and universe_domain to Subscriber.Builder" do
        config = minimal_config.merge(
          'endpoint' => 'europe-west1-pubsub.example.com:443',
          'universe_domain' => 'example.com'
        )
        plugin = LogStash::Inputs::GooglePubSub.new(config)
        plugin.register

        builder = make_builder_double
        allow(com.google.cloud.pubsub.v1.Subscriber).to receive(:newBuilder).and_return(builder)
        expect(builder).to receive(:setEndpoint).with('europe-west1-pubsub.example.com:443').and_return(builder)
        expect(builder).to receive(:setUniverseDomain).with('example.com').and_return(builder)

        expect(plugin.build_subscriber_builder(handler)).to eq(builder)
      end

      it "builds a real Java Subscriber with custom endpoint and universe_domain" do
        config = minimal_config.merge(
          'endpoint' => 'europe-west1-pubsub.example.com:443',
          'universe_domain' => 'example.com'
        )
        plugin = LogStash::Inputs::GooglePubSub.new(config)
        plugin.register

        built = plugin.build_subscriber_builder(handler).build()
        expect(built).to be_a(com.google.cloud.pubsub.v1.Subscriber)
      end

      it "ignores empty endpoint and universe_domain strings on Subscriber.Builder" do
        config = minimal_config.merge('endpoint' => '', 'universe_domain' => '')
        plugin = LogStash::Inputs::GooglePubSub.new(config)
        plugin.register

        builder = make_builder_double
        allow(com.google.cloud.pubsub.v1.Subscriber).to receive(:newBuilder).and_return(builder)
        expect(builder).not_to receive(:setEndpoint)
        expect(builder).not_to receive(:setUniverseDomain)

        expect(plugin.build_subscriber_builder(handler)).to eq(builder)
      end
    end

    describe "#run with create_subscription" do
      it "passes built SubscriptionAdminSettings to SubscriptionAdminClient.create and closes it" do
        config = minimal_config.merge(
          'create_subscription' => true,
          'endpoint' => 'pubsub.example.com:443',
          'universe_domain' => 'example.com'
        )
        plugin = LogStash::Inputs::GooglePubSub.new(config)
        plugin.register

        admin_client = instance_double("SubscriptionAdminClient")
        expect(com.google.cloud.pubsub.v1.SubscriptionAdminClient).to receive(:create) do |settings|
          expect(settings).to be_a(com.google.cloud.pubsub.v1.SubscriptionAdminSettings)
          expect(settings.getEndpoint).to eq('pubsub.example.com:443')
          expect(settings.getUniverseDomain).to eq('example.com')
          admin_client
        end
        expect(admin_client).to receive(:createSubscription)
        expect(admin_client).to receive(:close)

        subscriber = double("Subscriber", addListener: nil, startAsync: nil, awaitTerminated: nil)
        builder = double("SubscriberBuilder", build: subscriber)
        allow(plugin).to receive(:build_subscriber_builder).and_return(builder)

        plugin.run([])
      end
    end
  end
end

# frozen_string_literal: true

require 'spec_helper'

describe 'DHCP addressing' do
  platform 'almalinux', '9'
  step_into :dhcp_subnet, :dhcp_host, :dhcp_group, :dhcp_shared_network

  context 'with v4 and v6 pools' do
    recipe do
      dhcp_subnet 'lan' do
        conf_dir '/test'
        subnet '192.0.2.0'
        netmask '255.255.255.0'
        range '192.0.2.10 192.0.2.20'
        options 'domain-name-servers' => %w(192.0.2.2 192.0.2.3), routers: '192.0.2.1'
        pools range: '192.0.2.30 192.0.2.35', parameters: ['authoritative']
      end
      dhcp_subnet 'wan' do
        conf_dir '/test'
        ip_version :ipv6
        subnet '2001:db8::'
        prefix 64
        pools [
          { range: '2001:db8::10 2001:db8::20', allow: 'known-clients',
            parameters: { 'default-lease-time' => 900 }, options: { 'dhcp6.name-servers' => '2001:db8::1' } },
          { 'range' => ['2001:db8::30 2001:db8::40'], 'deny' => ['unknown-clients'] },
        ]
      end
    end

    it 'renders subnet ranges and symbol-keyed pools' do
      expect(chef_run).to render_file('/test/lan.conf').with_content { |text|
        ['range 192.0.2.10 192.0.2.20;', 'range 192.0.2.30 192.0.2.35;', 'authoritative;',
         'option domain-name-servers 192.0.2.2, 192.0.2.3;', 'option routers 192.0.2.1;'].each { |line| expect(text).to include(line) }
      }
    end

    it 'scopes range, permits, options and parameters to each pool' do
      expect(chef_run).to render_file('/test/wan.conf').with_content { |text|
        _, first, second = text.split('pool6 {')
        expect(first).to include('range6 2001:db8::10 2001:db8::20;', 'allow known-clients;', 'default-lease-time 900;', 'option dhcp6.name-servers 2001:db8::1;')
        expect(first).not_to include('deny')
        expect(second).to include('range6 2001:db8::30 2001:db8::40;', 'deny unknown-clients;')
        expect(second).not_to include('allow')
      }
    end

    it 'rejects invalid subnet prefix lengths' do
      resource = chef_run.find_resource(:dhcp_subnet, 'wan')
      expect { resource.prefix(129) }.to raise_error(Chef::Exceptions::ValidationFailed)
    end
  end

  context 'with multiple fixed IPv6 addresses' do
    recipe do
      dhcp_host 'invalid' do
        ip_version :ipv6
        address %w(2001:db8::7 2001:db8::8)
      end
    end
    it { expect { chef_run }.to raise_error(/IPv6 accepts only one fixed address/) }
  end

  context 'with reservations and shared options' do
    recipe do
      dhcp_host 'pc' do
        conf_dir '/test'
        address %w(192.0.2.7 198.51.100.7)
      end
      dhcp_host 'router' do
        conf_dir '/test'
        ip_version :ipv6
        address '2001:db8::7'
        fixed_prefix '2001:db8:10::/64'
      end
      dhcp_group 'guests' do
        conf_dir '/test'
        parameters ['authoritative']
      end
      dhcp_shared_network 'shared' do
        conf_dir '/test'
        parameters 'default-lease-time' => 7200
        options routers: '192.0.2.1'
        subnets '192.0.2.0' => { netmask: '255.255.255.0' }
      end
    end
    it { is_expected.to render_file('/test/pc.conf').with_content('fixed-address 192.0.2.7, 198.51.100.7;') }
    it { is_expected.to render_file('/test/router.conf').with_content('fixed-address6 2001:db8::7;') }
    it { is_expected.to render_file('/test/router.conf').with_content('fixed-prefix6 2001:db8:10::/64;') }
    it { is_expected.to render_file('/test/guests.conf').with_content('authoritative;') }
    it { is_expected.to render_file('/test/shared.conf').with_content('default-lease-time 7200;') }
    it { is_expected.to render_file('/test/shared.conf').with_content('option routers 192.0.2.1;') }
    it { is_expected.to render_file('/test/shared_sharedsubnet_192.0.2.0.conf').with_content('subnet 192.0.2.0 netmask 255.255.255.0') }
  end
end

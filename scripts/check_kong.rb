# Check rendered objects rather than inferring Service defaults from values.
require 'yaml'
cloud = ARGV.fetch(0)
objects = YAML.load_stream(STDIN.read).compact
find = ->(kind, name) {
  objects.find { |r| r['kind'] == kind && r.dig('metadata', 'name') == name } ||
    abort("Missing #{kind}/#{name}")
}
services = objects.select { |r| r['kind'] == 'Service' }
proxy = find.call('Service', 'kong-gateway-proxy')
abort 'Expected one private proxy' unless services.select { |s| s.dig('spec','type') == 'LoadBalancer' } == [proxy]
abort 'Unexpected NodePort or external IP' if services.any? { |s| s.dig('spec','type') == 'NodePort' || s.dig('spec','externalIPs') }
abort 'Unexpected proxy ports' unless proxy.dig('spec','ports').map { |p| p['port'] } == [443]
abort 'Missing source range' unless proxy.dig('spec','loadBalancerSourceRanges') == ['10.80.0.0/24']
abort 'Admin must be internal' unless find.call('Service','kong-gateway-admin').dig('spec','type') == 'ClusterIP'
key, value = {
  'aws' => ['service.beta.kubernetes.io/aws-load-balancer-scheme','internal'],
  'azure' => ['service.beta.kubernetes.io/azure-load-balancer-internal','true'],
  'gcp' => ['networking.gke.io/load-balancer-type','Internal']
}.fetch(cloud)
abort 'Missing internal LB annotation' unless proxy.dig('metadata','annotations',key) == value
abort 'Unexpected AWS LB class' if cloud == 'aws' && proxy.dig('spec','loadBalancerClass') != 'eks.amazonaws.com/nlb'
{'kong-controller'=>[2, 'edge-controller'], 'kong-gateway'=>[3, 'edge-proxy']}.each do |name, (count, role)|
  spec = find.call('Deployment', name).fetch('spec')
  abort "Wrong replica count for #{name}" unless spec['replicas'] == count
  abort "Wrong pod labels for #{name}" unless spec.dig('template','metadata','labels','role') == role
  abort 'Missing spread rule' unless spec.dig('template','spec','topologySpreadConstraints',0,'topologyKey') == 'topology.kubernetes.io/zone'
end
policy = find.call('NetworkPolicy','kong-proxy-ingress').fetch('spec')
abort 'Wrong Admin API source' unless policy.dig('ingress',1,'from',0,'podSelector','matchLabels','role') == 'edge-controller'
abort 'Missing disruption budgets' unless objects.count { |r| r['kind'] == 'PodDisruptionBudget' } == 2
puts "#{cloud} · private HTTPS proxy, internal admin, two controllers and three gateways"

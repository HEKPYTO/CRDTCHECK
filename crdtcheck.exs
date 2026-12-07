%{
  targets: [
    %{
      module: DeltaCrdt.AWLWWMap,
      property: :spec,
      initial_seed: {1, 2, 3},
      max_runs: 50,
      compress_aware: false,
      include_compress: false
    },
    %{
      target: Crdtcheck.TestSupport.DeltaTarget,
      property: :spec,
      initial_seed: {1, 2, 3},
      max_runs: 50,
      compress_aware: false,
      include_compress: false
    },
    %{
      target: Crdtcheck.TestSupport.RiakOrSetTarget,
      property: :spec,
      initial_seed: {1, 2, 3},
      max_runs: 50,
      compress_aware: false,
      include_compress: false
    }
  ]
}

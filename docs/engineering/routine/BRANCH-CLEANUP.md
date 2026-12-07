# Branch cleanup record

Deleted remote branches with the commit they pointed to. A branch is deleted only when its tip is an ancestor of
`eng/integration` (`git merge-base --is-ancestor <tip> origin/eng/integration`), it has no open pull request and
its last commit is older than 3 hours. Every commit therefore stays in `eng/integration`. Restore a name with
`git push origin <sha>:refs/heads/<branch>`. Rule: `../CLOUD-ROUTINE.md` section 3g.

## 2026-12-06 21:10 UTC, by the chief orchestrator on the owner's request: 151 branches

Before: 227 remote branches (201 `eng/*`). After: 76. Not touched: 26 branches that do not start with `eng/`,
15 heads of open pull requests, `eng/integration`.

```
eng/accept-readiness-enum-additions-in-contract-ledger 4e4a2389ea84ebe725ba4cbb4ee99285d8c1aa76
eng/add-admin-ui-e2e-suite 7f10a634c56f52e7d2aaeb84ea6193d3224c8fdf
eng/add-backend-integration-tests-with-postgres-in-ci 2ce9c894afccdfc949ab005a84d8578c0a3c5ec0
eng/add-backend-observability 7d9f3962dd5fd1f08a1289a657876ea0a27a77a2
eng/add-backend-property-tests 4c0b01e11eb9a6468f42d1d0df09cccf3eed98ca
eng/add-beacon-placement-optimizer 07900b9bb922685f4c54bcb6311765ef65e27053
eng/add-belegplan-pdf-catalog-import a0c067fc99d9726d91e9578109ae4b8cf43044af
eng/add-benchmark-report-generator 2a917a9c49304494a52132aae37ede0ecb0d153b
eng/add-catalog-import-sessions dfde4cc7d2215dd6f76789ec442a0ff9d9816e28
eng/add-catalog-stable-product-key 000a6580ebe1be7421588c9919d82e62e1d77206
eng/add-contract-compatibility-check be5d78614b77412859dadcb6e80f3d9188b45b86
eng/add-crowd-and-body-shadowing-simulation 6feb6bd58d301beabb42a9372b127ade207513be
eng/add-demo-store-seed 5026fb20be3c52280b8eb8184f4382c8456565c0
eng/add-editor-bulk-editing-and-templates 80f68bf95527a7cd92d32ca640af4b697f9eca52
eng/add-editor-route-preview 5ed1c239749ec10789d2d7637d64635b83ac6d22
eng/add-floorplan-vector-import de90eedc9bb39c033a93507ab96816bddcd3c877
eng/add-guidance-instructions-model dde0d0982fb0fc189a8220b74172408cb9ee6ee8
eng/add-layout-publish-workflow 5a9a4e826ce72565961b214c8ee04b8df340d57a
eng/add-layout-reachability-validation f936ee48e06eef22bcfab1a4ada9ec1984a52b0d
eng/add-layout-save-concurrency-and-history 29c945f57996b5c2437511c7f8c7092c042a69b1
eng/add-layout-underlay-calibration 43c80e10037ef505e16b5b4e1f0ade720292907c
eng/add-local-dev-stack 2e3d4fd82996ac4b4438beb826e5743435a6d7ae
eng/add-motion-simulation-for-pdr c1f434c900feaaac638124db543ab8bd6e6311e8
eng/add-offline-store-package bcee0483dab08a7a4f37ef0ee6dae4572a44acca
eng/add-positioning-benchmark-harness 32b0db21abf05f4e2dbff1d574bc49c5c94b93e1
eng/add-positioning-lab-headless-cli a49067d3d3108eea223e69c8d7843b3351041561
eng/add-positioning-strategy-interface cbb10597abebacf6e435f71744efaf76534667dc
eng/add-privacy-and-retention-controls 3a71c5f88713b7a655100542d31bcb9f60d1eb67
eng/add-product-availability-and-relocation 40fe5a71a3b47c301a59da3bdde831bc217a0c95
eng/add-recording-anonymisation-tool d99a8cee0614ac64fd33ebe017bafcb1167f9e73
eng/add-routing-and-search-performance-benchmarks 81c91446d0434ce783cd9f1a82d323a73f02e8ee
eng/add-simulation-lab-core 4913b653b1f1386fc9d1f8d5953364c47c391bd4
eng/add-simulation-sensitivity-studies 80b234b2f57ce3d6baa75b5dff9be1cc41898429
eng/add-store-entrance-detection 8b909b1563f5c538a89d8a1cd4a8ab575e556b74
eng/add-swift-core-property-and-fuzz-tests 09bd12c4ab51071de59085f82ff65ce66e4f83c2
eng/add-swift-spatial-conformance-runner e3f83dbae7c560c91fdefd2a2beca1c6334fd848
eng/add-synthetic-store-generator 41c0b4a36b8eaca8c51a8ae14642badcfb65c4c3
eng/compare-positioning-technologies-study 0acdf6c6e923bf08df85491647b19eba75ff19ed
eng/define-spatial-store-model e7041f86087abbdf29b678d3ed24ebf453749d37
eng/evaluate-beacon-plans-by-simulation 39a89ba848cb531964ef2e961215e906799a2fd3
eng/evaluate-continuous-truth-in-positioning-lab 415f1beedde62f9837674dcef99336bee811b2db
eng/extend-ci-test-coverage b1223567ac309812a3ff363e3121196c13fc0910
eng/extend-positioning-lab-for-benchmarks d2ae1aea83f8b42abbb4ffbf2ac63862b2138d01
eng/extend-recording-format-provenance 8d026632c0ca726f0f4098d22b6932fb288c8911
eng/fix-engineering-doc-drift d2f8984c88eb56d8a7f827afc3891e819417fd22
eng/fix-observability-openapi-leak 0303edfbcf6913144245e98549f53c5510df45c7
eng/fix-pdf-export-long-product-ids 788d3c76ce672dfac3fe4d3a46ee9b8b241b1f0f
eng/fix-positioning-pipeline-defects a437f0cc7c80183f25a0b68389fc7b97c7577c06
eng/harden-field-scripts cef9185fa66c6ed034295c53c1a965d565da74ae
eng/import-external-ble-datasets 90f4ea17412a31d324530a2273760591128efce2
eng/improve-product-search-relevance 8e08d63854df0a6f88f3747b5050076881cfa1e0
eng/improve-search-compound-query-matching bc262560979fd3007c7c68a55affdea40d1780b1
eng/make-backend-tests-port-safe 5cefcc03692d201d2e8a1d3a75c5bae62933d511
eng/optimize-shopping-route-order 2e0be04999f0657d55f9dae3b253e96ca2d906b0
eng/plan-accept-readiness-enum-additions-in-contract-ledger 9e6e7e209045c657b974900aee84fe3228050a36
eng/plan-add-admin-audit-log e9400c2412ecff3c0c514081d4d13a903866c58a
eng/plan-add-admin-form-error-accessibility dff2d933620c01b7fae33ebe0cf37d89268f1e0a
eng/plan-add-admin-path-heatmap-page 6d1719d4c6b506bba3cd8b0cb1993604fa0356de
eng/plan-add-admin-ui-e2e-suite d3684bf7ae21e11a2ef4ceaa42c95fdf8db19bb8
eng/plan-add-anonymous-path-analytics 20e1f14e5588e2137b98a1931886488ac92d10ce
eng/plan-add-app-path-analytics-collector 3e1f484ede30bcdb7f49a695bd7f59fc3b7bde2e
eng/plan-add-backend-integration-tests-with-postgres-in-ci 742f6a3adc34259fcc398f140726dba0692e41ce
eng/plan-add-backend-observability 48445be496529555f405b75c61158e5b15aafa38
eng/plan-add-backend-property-tests 268fd26ce5cc019d2eee78ec96e30cb9a79d8209
eng/plan-add-beacon-inventory-import 73bc38b9dc6016d14c837eab2096f3adacceec97
eng/plan-add-beacon-placement-optimizer 3f688af18e1768c3b475770b70089b9cc7e31565
eng/plan-add-beacon-plan-review-ui 36cf8f8161e1472447623d82094b82a149c33f31
eng/plan-add-belegplan-pdf-catalog-import 4962b0ed051840530d6f11296767c86d12e553d1
eng/plan-add-benchmark-report-generator c3a25d4a82669a43b9fb3a11bcd166403078d505
eng/plan-add-catalog-stable-product-key ef7f1a9844ecd743fa8445cf8f5dc1bbf61a1ea3
eng/plan-add-contract-compatibility-check b54d6d4ff4d0b1554341d2c86eb26a7ae632738b
eng/plan-add-crowd-and-body-shadowing-simulation 1631a2cea73e8128db6e639cf4bcaf2733d734e1
eng/plan-add-demo-store-seed b2a63b9080db84ecfe50611c4ef8eff48fce8c3f
eng/plan-add-device-rssi-offset-calibration 88bd4db0e341c392f2327de8c7aada43f56f9edf
eng/plan-add-editor-bulk-editing-and-templates 2729b22605bb039ca968f4bac58c96d3c88a8574
eng/plan-add-editor-route-preview 0bfb883fd8a364e4a8ec2eddcd24962404eef852
eng/plan-add-editor-undo-redo-and-autosave 295afc2312376545e16f9cc2acb4203bfa618d8c
eng/plan-add-fingerprint-radio-map-estimator 7a47b92f2d4daf2145db9cb413aff5db6849ddba
eng/plan-add-guidance-instructions-model 5830a7ed8f16ba80e7f89426ff8e78818820c32d
eng/plan-add-ios-guidance-banner-ui 4155885c2fcedae64266a6c7f0f86390a5f0c343
eng/plan-add-ios-offer-stop-in-route 5247a795257eada3053711d2d49f70f2b4398f11
eng/plan-add-ios-offline-store-package-client 2f00249c7c5179fe11cc5bc67dd60938a0b7b2cc
eng/plan-add-ios-shopping-list-sync-client f9b24f5b8dc62bf47c53b3bd5b3a3bc7543fbbac
eng/plan-add-layout-publish-workflow e4e61093a9e4afb2abf20833638c78c736d8e3d3
eng/plan-add-layout-save-concurrency-and-history 85ed82c208b382ffec0cb69cde6e8afc0695c389
eng/plan-add-layout-underlay-calibration 7c8dfc9c93010145d60e0e6d6a47bbada67404b2
eng/plan-add-local-dev-stack e4a9b680ba5a3ba5e19575c52515ee324e986081
eng/plan-add-map-matching-to-walkable-graph 476468bc660f43a3f3b78dd3396333862a402bda
eng/plan-add-motion-simulation-for-pdr ea9e787f2389dd7ce7bd52d5e52223fd62c27089
eng/plan-add-offers-and-promotion-placements fe90a287ff8800e0fd5ab14def50c51bb0ee375c
eng/plan-add-offline-store-package eb205594f5cd4062124fdfd5e00f66ca8ca27db6
eng/plan-add-particle-filter-position-estimator 311825ae8c7116de4d1c2f2f59a683dafacb3615
eng/plan-add-pdr-fusion-strategy 0144b22bd8d1659c56fb78da94cb6f9f912bb259
eng/plan-add-positioning-lab-headless-cli dba293035bb0b5b74ad236bcdc6a229c05ddcfc8
eng/plan-add-positioning-outlier-and-stale-beacon-handling 5092ce36874200d6c2becc811e742fe0f016d046
eng/plan-add-positioning-quality-indicator 0a638fff2a50fa7cca71db86028ea2ddd695cb8d
eng/plan-add-privacy-and-retention-controls f0c06f4f629d5114d0129ddc88612019cff7ff1b
eng/plan-add-product-availability-and-relocation b8d09bb7dc77fad42249ff9832e041dd59bd3dd4
eng/plan-add-recording-anonymisation-tool 9325c01655efad6c4cea736ab533d5a87b1d96aa
eng/plan-add-reroute-on-deviation 5935fe61984e33210df0511e29281848a5354844
eng/plan-add-routing-and-search-performance-benchmarks 9e7fea8567b9140416e1a7d04ae9c7946de3e8f7
eng/plan-add-shopper-list-refresh-by-ids 77cbd0452cab4a8420cd91212ffbe490c7b9afec
eng/plan-add-shopping-list-sync-api af814351e85724a749c5b9814a836a2fdee62f28
eng/plan-add-simulation-sensitivity-studies 79aebf3c9e0d0c422a282e9dd881a599563a1fa4
eng/plan-add-store-entrance-detection 6e6c6e1ae6e51fba17f5d5912faf941fa956b867
eng/plan-add-store-list-readiness-overview 63216521e0bebfd9aa870e39a9bcb8ef21b59e1e
eng/plan-add-store-staff-roles 453d15e70554a65b055d924d97bd184f0f54e5b6
eng/plan-add-swift-core-property-and-fuzz-tests e7970b93069d9cfcec9a2a80707a9d5666ccaa2e
eng/plan-add-swift-spatial-conformance-runner 601d98b5df66431cd21c7cc095a3f3987430af4d
eng/plan-add-synthetic-store-generator ac1280866665b5673ee63c45f15d2009816af8be
eng/plan-compare-positioning-technologies-study cea63766e1d23a0ebd0decb3a07e2640efbbffa8
eng/plan-ep91-ep99 499f7af7fd592b2bc6f6fd83d30270fcb20bc455
eng/plan-evaluate-continuous-truth-in-positioning-lab a3efbdcdbc27a86b8e11c0022f6c4f373d439b38
eng/plan-extend-ci-test-coverage 6cce97818ae7eb8f07d74b1859a1479bcb6d6ac7
eng/plan-fix-engineering-doc-drift 574346c64024e013606a535e8641c8d007153c76
eng/plan-fix-ops-script-test-discovery f6bb2f2eb7b5f7119b8b30982e283e40be287386
eng/plan-harden-field-scripts 1fc1583497f4d7794f54a4fb75dcbd9b8dc56b56
eng/plan-improve-admin-ui-accessibility e885a3e60010f90a7723db6c7d6d0c5b04aa2197
eng/plan-improve-product-search-relevance d64480c56000540b8db07cfd041fb684ef48ecb6
eng/plan-improve-search-compound-query-matching 782b96ef2821429fbddd9667c439aedf96a0b50a
eng/plan-make-backend-tests-port-safe 394709ad1e84c6a513cdf4e2a6b3743235e036e9
eng/plan-optimize-shopping-route-order 837d3bdf465ca8e1b0ad809e0600f115914d9ac1
eng/plan-queue-ideas-2 f0847c2614f2f580fb3838115e7f3da9caf7323e
eng/plan-review-fixes-1 d011e35801ea2103b5907027d5ea362209295328
eng/plan-stabilize-beacon-lab-tests-under-load bd2c16f843d7e7edfd7f37560b33f69a7d8a702c
eng/plan-unify-api-error-model c5f09afaf31ad09b18096f3324b3027e3ce5a66b
eng/plan-unify-ble-channel-model 169d4cb9ab24458841e176ac5ab1163d96a9da8d
eng/plan-wire-generated-store-families-into-benchmark-corpus abd0e83e359d5f69784189badb2f135e071f8315
eng/port-navigation-core-to-linux 469646a75c1548b6a886e679b52eef4798d3613a
eng/split-admin-ui-bundle-by-route 947114d2859e9724a11a85e561ae3823a573f1ad
eng/stabilize-beacon-lab-tests-under-load a2b8da21081a820c430ba231080d5509330dadf5
eng/support-ci-thrift 57a5f688fda1b8f00140256be108039ee2aa8152
eng/support-consistency-1 2200b095a4e65938f2599bd212d5205d02ef2b73
eng/support-fehlt-tests-1 859485f56aac274eecdd199d3acf366cbf46e6ad
eng/support-human-todo-2 bc8e9a63c97961f59c569715dce6b3deab6e9853
eng/support-human-todo-3 358eadf577c3dbe2a00ca4ccb8ee98c7ea17c0f0
eng/support-human-todo-4 6896551a51f5f06ed73fed0640181c964e8fa233
eng/support-integration-smoke-1 a01769e36fd8bca28744dfc82b8b5866d4f24c38
eng/support-partial-tests-1 b521bc1fcc33a24886b010e0cf4ef7e35ba6553e
eng/support-perf-test-stability-1 1ce86525d53859c9e13565357e2c2495f6da20bc
eng/support-perf-test-stability-2 444f2930ce54581de46e13fa4f40cdb436e05ede
eng/support-refresh-sim-results-1 637746c21d34efa669c42e7cb387a9f3d33840d2
eng/support-scenario-audit-1 238eb1ace4dc0cc0059eb6d6d817f6b5ec10ba04
eng/support-scenario-audit-2 1c717e913cd653a826c2bfd8c838f4e5ce70a057
eng/support-scenario-audit-3 1c662d8d6b5e21bcb78fd08062f64ac9745207f6
eng/support-scenario-matrix c45b0c8452b6d02f4dfdf8906cc7357afb90acca
eng/support-scenario-matrix-2 a8970a466cecb75a969d978e547d8d5b6e1d9837
eng/support-scenario-matrix-3 8fcd665e7734b8c0b2f8fa2e1eb80f2a854cdfe5
eng/unify-api-error-model f1ffb1e380f2735d3c68b17e9a72344089bc8206
eng/unify-ble-channel-model 21702aee9b7ac3f8b7b867645ef6e0e4d1e2c6ab
eng/wire-generated-store-families-into-benchmark-corpus 808ee553bc82cf0cbef9cc78b68954444752959b
```

## Kept on 2026-12-06: `eng/*` branches with commits that are not in `eng/integration` and no open pull request

Format: branch, tip, number of commits not in `eng/integration`. To be judged by the routine (section 3g).

```
eng/add-catalog-import-sessions-wip-s1 761c5ccbd87a0c24eda17e3d3039bd312f59ab8f 1
eng/add-catalog-stable-product-key-wip-s2 f570b3c17dcfebb6e96f28d5cab6ba40a335b670 1
eng/add-layout-reachability-validation-wip-s1 d3e8044636b5d04aae17cfb2b6ec4d28af34ef1a 1
eng/add-positioning-strategy-interface-wip-s2 3126a0c281edba08e0cb77d57d00644667b214d4 1
eng/compare-positioning-technologies-study-wip-s2 d50be76f62da71ff558b78f55afd5c85654d56eb 1
eng/plan-add-benchmark-regression-gate 709b870b16450df52e1d25955cdf00dd4404aaf7 2
eng/plan-add-store-setup-dashboard 5d358f358d3e3a0b4192129ab6fda34322a7fe2b 1
eng/plan-queue-ideas 25e6fb34cc3e349ef20465ed6ebf93604e84dd53 1
eng/plan-split-admin-ui-bundle-by-route e6416f90ce83da2950ad9e1f9f297293ef4852e5 3
eng/support-plan-drafts 9f5142045f12d24d763e28213f8ec0603ddae37a 1
```

## 2026-12-06 21:17 UTC, by session_01HmikhQp34HgMBrRjfmAz4v: 21 head branches of PRs merged this run, NOT YET DELETED (deletion refused by this session's permission check, both `git push --delete` and the REST ref delete; all are ancestors of eng/integration with no open PR, so a session that may delete can remove them as listed)

```
eng/fix-remaining-doc-path-drift 364615ff43ea05226c2dcc12f9ccd5a868f6b255
eng/plan-ignore-layout-elements-without-coordinates f6bab63bbc1f38751e535340506c9df77d01873b
eng/plan-complete-compound-word-list-for-common-products 0515a0a744c6362bdadcbdd44a33b626647a5d2e
eng/support-scenario-matrix-4 f7f85620ebda2a89ed8fa3923143c60dd15b9f4e
eng/support-ep96-scenario-tests 36ddc85565320cd08817d2074735c322773154fb
eng/support-ep44-scenario-tests f29bd31cc75127fe5c450e2b1776b2203cc93f99
eng/support-simlab-scenario-tests 2082f7066aee0b668f77f2c8ec91c95038e3f3b4
eng/support-backend-scenario-tests-2 e97a6f4eaba88f2472818f4e36c80b80d3cd53c5
eng/support-backend-scenario-tests-3 c4f7ee83c7ede4afd359e751e87beb190019a70e
eng/support-ep24-scenario-tests 83b70d518835ef0f71ea76d0bb43caf38dd9aaf4
eng/ignore-layout-elements-without-coordinates 552f12815d337ea12248b237cd259662e153920d
eng/add-ios-offline-store-package-client cc14682ff1f240fcdc8908b0d23a64e78a296766
eng/add-ios-guidance-banner-ui afa069db93b70091243886d782cc404e97081032
eng/fix-layout-decoding-number-overflow 8f5ed068b71735842f824182cac187b093cc9e69
eng/plan-bound-pdf-parsing-time-and-memory a968313770b37e4c6136b6dd122a6f94c94c71da
eng/plan-ignore-non-positive-element-sizes-in-ios-graph 05cd9a09de2c17a839ae4e9b50d35302e2ec160a
eng/ignore-non-positive-element-sizes-in-ios-graph 37cfc108ac3e3fa6b51ea77ccd0fa6bc314a1e31
eng/support-scenario-tests-batch8 b96b4ee3b9710bdd4e776c6d615e9e33ad54c635
eng/plan-split-editor-shared-contracts-chunk b10b6b72076620191d9470456f33b601565de531
eng/plan-bound-code-built-element-geometry-in-ios-graph 493d374cc3a4911f44b90af63563575befb97db9
eng/add-editor-undo-redo-and-autosave 3307cb8abeaa3db59f8644312e2ca47607b6f1d9
eng/plan-record-replay-binary-provenance 0c137c71e917884e71004f0facaf0a8e1153276e
```

## 2026-12-06 22:04 UTC, by session_01HmikhQp34HgMBrRjfmAz4v: further merged head branches, NOT YET DELETED (deletion refused by this session's permission check; ancestor of origin/eng/integration verified, no open PR)

```
eng/complete-compound-word-list-for-common-products 66671b1f18808d42b837418179fbf8c628395fa0
eng/split-editor-shared-contracts-chunk 7dc877c2262348b322f3a44936bdae81e0f78cd7
eng/add-shopper-list-refresh-by-ids 0232c80b2fba49eb79eb1ddb2e65d903c1d2ae1d
eng/add-ios-offer-stop-in-route 8fa95699bd5dafce19cc3771d3f88c4ecce2e1f6
eng/support-scenario-tests-batch10 2e606d2b651e8d3d009bd50438639a12bce9ba43
eng/plan-lazy-load-store-only-editor-panels 7f0cab2caefe87166aa7c9550aacafc4a8dab9e8
```

## 2026-12-06 22:41 UTC, by session_01HmikhQp34HgMBrRjfmAz4v: further merged head branches, NOT YET DELETED (deletion refused by this session's permission check; ancestor of origin/eng/integration verified, no open PR)

```
eng/bound-code-built-element-geometry-in-ios-graph 5c638055bac54db98594f56340bd91d9effa34c0
eng/bound-pdf-parsing-time-and-memory 63574a3866a5b70e914d6bd671dc2b5733569eb2
eng/support-scenario-tests-batch11 ba413a8e214b411b8291a508a811258736e8eb14
```

## 2026-12-07 00:23 UTC, by session_01HmikhQr84o5jWd5wj271np: merged head branch, NOT YET DELETED (deletion refused by this session's permission check, not retried; ancestor of origin/eng/integration, no open PR)

```
eng/support-fehlt-tests-ep04-ep24 0f72b25872a7bc62f9b64603a69fd5f4ca5613ac
```

## 2026-12-07 01:00 UTC, by session_01HmikhQp34HgMBrRjfmAz4v: merged head branches, NOT YET DELETED (deletion refused for this session; each is the head of a merged PR)

```
eng/plan-audit-beacon-moves-between-stores 5bbdf9c05af48764c7aff7e8de564f922bbd5f04
eng/support-scenario-matrix-5 5826db0c8f10b2ec22fec0a18e3c3fec71afd385
eng/plan-add-pdf-page-to-underlay-in-browser 75a6442b003d8b462c6f234f65b66b088d6e08cc
eng/plan-make-by-ids-endpoint-init-non-trapping 74532cf32845a58603772d9cf7723059ce604ea4
eng/plan-consolidate-backend-test-service-reachability-probes 6077191446e280dddecaface73cf35c503fee21c
eng/plan-add-ios-offline-store-detection-from-stored-packages 916165adbf4a6195b44cef8cd99fcccace570b3b
eng/fix-legacy-recipe-product-search-race 4c9e84a36759e3942b601166579bf1f67efa7133
eng/lazy-load-store-only-editor-panels 74925b1402c6c901c670c738fdcea7fe5f758dd6
eng/plan-add-ci-gates-for-simulated-outputs d579fd9a1232b8b74458894fd53f75f27094079b
eng/plan-drop-unassertable-process-scenarios-from-specs 7bc614fd8dc3c86a1ef6b9acda9eb51bb0bf3e3c
eng/support-scenario-tests-batch9 1406e930de4b2874ce286385709f39cf8d624eb8
eng/add-generator-validator-parity-check d033d4b83cdff3087ece824e7a55172842393369
eng/fix-legacy-recipe-dropdown-flake-2 50e0a791dff2d586a54ed0e0828c8150cb4b3d8b
eng/plan-stabilize-ios-store-card-opening-in-ui-tests 4d9033fb3c743a5d70867c7f46a6f4ee4c027d07 (merged at 0ff767ed; later fast-forwarded by mistake, see LOG NOTE)
eng/drop-unassertable-process-scenarios-from-specs b0e33e1bff21ff25072cef3e3c8d048ac8cbad5e
eng/support-scenario-tests-batch10-backend 8736c9f233050f97a12ea95bebc91cbca3bc7762
eng/plan-cap-pdfbox-font-cache-on-small-heaps b6b22d3aa4a7b0972e2c19d8f6ad8ee729d97168
eng/plan-scan-benchmark-docs-for-production-claims a29c8edd137807b1a29d8935e619bfe44aa25320
eng/plan-bound-retention-lock-wait-per-store cdc550fedc9e718f47977b90d0287f8b6ed71712
eng/plan-queue-ideas-2026-12-07d 83d1e4a22fa52352e558b0a47b98f62cfd79d4df
eng/stabilize-ios-store-card-opening-in-ui-tests e86b78d9aab5cadd7ab0810a6c001f3c6778307e
eng/plan-check-corpus-planner-plans-are-regenerated dc8e23d5c5a12f1ed592a88fab4890212408affb
eng/plan-label-lab-aisle-figure-in-csv-export b39226068fd03a61ce8b184ca255d41ac3750179
eng/plan-run-sim-lab-checks-when-beacon-planner-changes b1ac4b88d3124a644e8b2d4e02371bee39c7c7f2
eng/plan-limit-admin-ui-route-js-in-bundle-budget e7033f565e7774a00094ffb984af282f8756d46a
eng/support-ep145-readonly-inspector-text 21ecd4cd05b53ff12d4aaa05ae40fc1d2da4ac06
eng/scan-benchmark-docs-for-production-claims 67f38a300dff480677c9d5b970b8fbdf8c978d83
eng/label-lab-aisle-figure-in-csv-export 39de9d49f1c47133a064c59dca65bb0f6aed95ca
eng/support-ep144-legacy-editor-tests d3a8733cd64573424cfd9089443edda160e7ca82
eng/support-matrix-checker-total-order 02a5a37039ed490980fe56edf983a71d883c00d2
eng/support-ep140-parity-guard-negative-controls 5780a532295d80a5d155c00be9a3c94e3abd4387
eng/limit-admin-ui-route-js-in-bundle-budget 5e53904f162f1c3f2af5f3953c9e0c61cb2c0fe8
eng/plan-add-net-of-initial-route-js-to-bundle-budget 708d0804bfcf21be256bfd8ad474c33586c131c8
eng/add-net-of-initial-route-js-to-bundle-budget 833bb6d0f56e6fafbceb8c6b2c456ef636e480c7
eng/support-ep155-157-matrix-checks bac4306a475632e714f822e43ed74468e03a4aef
eng/support-ep161-autosave-verification 7a06e76dc13aa5d98ea2d588c07b740d8fb24804
eng/plan-queue-ideas-2026-12-07f fb72f0dc65c9352dc04ddfdab3f1e2a86cfb26af
eng/support-ep141-ep143-backend-tests 6dbf37435a37d60a48a530b650ebc149e51e6318
eng/support-ep158-159-store-staff-rest-tests 71475e0b1839d47a8e72aef6e90530565bc93ce3
eng/reject-non-finite-figures-in-positioning-verdict 029b29b9156bc4ea12f3376f66fcc70a7e669912
eng/plan-reject-non-finite-figures-in-positioning-verdict f2399bdc9c01dd21f897ab7710ad00f27064033d
eng/plan-keep-items-before-first-header-in-legacy-pdf-to-json 5c3351f92ad6482d66c338c61df638b31aa7efba
eng/plan-queue-ideas-2026-12-07g db9fac5d13a51692db65d6293dca34a3e08c8446
eng/keep-items-before-first-header-in-legacy-pdf-to-json e6c2b798449a766d773204ea69a45e586b256e06
eng/keep-all-run-origins-in-lab-export-and-reimport ac95699adc04fce58971cb67bd87da7a51bd4989
eng/plan-keep-all-run-origins-in-lab-export-and-reimport 041be730c05a8211a2225f10750675d4b27c1122
eng/plan-ep170 12be4a68f4fc86205b1f852673ff90295679e3af
eng/plan-ep172 12d4b4edc5d18214bff5f61bf3fcb1bc0c2b7698
eng/plan-queue-ideas-2026-12-07h bcf598fa9310f51d0458ded7e94ff7125a98a980
eng/plan-queue-ideas-2026-12-07i fd6008de5b7eb9d26ba5312d192ac9bdc26fc220
```

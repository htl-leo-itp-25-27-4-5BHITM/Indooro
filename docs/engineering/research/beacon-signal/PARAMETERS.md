# Signal model parameters and their origin

Every parameter of the simulation (`tools/sim-lab/indooro_sim/signal.py`, class `SignalParams`) with its default
value and the class of evidence behind it.

Origin classes used in all Indooro research documents:

| Class | Meaning |
| --- | --- |
| OWN | Measured by the Indooro team. **No such data exists yet.** |
| EXT | Computed by us from a public real dataset (not measured by us). |
| LIT | Taken from a publication or manufacturer document (see `../ble-signal-literature.md`). |
| ASM | Assumption without direct evidence. Must be replaced by OWN data. |
| SIM | Output of the simulation. Never a measurement. |

## Model

Received power of one advertising packet from beacon *b* at receiver position *x*:

```
RSSI = P1m(b) - 10 n log10(max(d, d0) / 1 m)      path loss (log-distance)
       - L_shelf(b, x)                              shelving between beacon and receiver
       - L_body(heading, direction to beacon)       user's body
       + S(b, x)                                    spatially correlated shadowing
       + F                                          fast fading, independent per packet
       + O_device + O_beacon(b)                     constant offsets
```

Packets are sent every `adv_interval_s`, dropped with probability `packet_loss` and dropped when
`RSSI < sensitivity_dbm`. iOS ranging is modelled as one value per beacon per second: the mean of the packets
received in that second.

## Parameters

| Parameter | Default | Class | Basis |
| --- | --- | --- | --- |
| `p1m_dbm` RSSI at 1 m | −65 dBm | LIT | Accent iBKS 105 data: −66 … −68 dBm at −12 dBm TX. The TX power of the Indooro beacons is unknown. |
| `n` path-loss exponent | 2.3 | LIT + EXT | Literature indoor 2.0–2.6; UJI library fit 2.25–2.64. |
| `d0_m` near-field clamp | 0.3 m | ASM | Avoids the singularity below the antenna distance. |
| `sigma_shadow_db` | 5 dB | LIT + EXT | Literature 6–9 dB total; UJI residual 6.2–6.4 dB total. Split into slow (5) and fast (3.5) part: √(5² + 3.5²) = 6.1 dB. The split is an assumption. |
| `d_corr_m` shadowing decorrelation | 3 m | ASM | Gudmundson model; typical indoor values 1–5 m. No BLE supermarket value found. |
| `sigma_fast_db` | 3.5 dB | EXT | UJI: standard deviation at a fixed point, median 3.8 dB (P25 2.7, P75 5.4). |
| `obstacle_model` | `per_metre` | ASM | Loss proportional to the path length inside shelving. |
| `shelf_loss_db_per_m` | 2.0 dB/m | ASM | **No measurement for filled supermarket shelves found.** UJI book shelves: 1.1–2.1 dB per shelf of about 0.9 m. Metal shelves with goods can be far higher. |
| `shelf_loss_var_db` | 1.5 dB | ASM | Random extra loss per shelf element (different goods). |
| `max_obstacle_loss_db` | 24 dB | ASM | Cap: diffraction over and around shelves limits the loss. |
| `body_loss_db` | 10 dB | LIT | Literature 10–20 dB when the body blocks the path; lower bound used. |
| `sigma_beacon_offset_db` | 1.5 dB | ASM | Unit spread and mounting differences. |
| device offset | 0 dB, varied ±8 dB | LIT + EXT | Literature spread between phone models about 13 dB; UJI 17–19 dB between two Android models. iPhone spread unknown. |
| `adv_interval_s` | 0.5 s | ASM | Advertising interval of the Indooro beacons is not documented. |
| `packet_loss` | 0.1 | ASM | UJI scan detection rate under 3 m is only 0.66, but that is an Android scan artefact. |
| `sensitivity_dbm` | −95 dBm | LIT | Typical BLE receiver sensitivity. |
| `ranging_interval_s` | 1 s | LIT | Apple CoreLocation ranging delivers about one averaged value per second. |

## Consequences

- Five of the parameters that decide aisle accuracy (shelf loss, decorrelation distance, advertising interval,
  transmit power, device offset of iPhones) are assumptions. The absolute numbers of the simulation are therefore
  not a forecast for a real store.
- The simulation is used to compare methods under the same conditions and to test how sensitive a method is to
  each unknown parameter. Each unknown is varied in the experiments instead of fixed.
- The measurement protocol in `../../SPRINT-BEACON-RESULTS.md` (section "Messprotokoll") lists which physical
  measurement replaces which assumption.

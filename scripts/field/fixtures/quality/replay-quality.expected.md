# Reliability table (replay output, simulated unless the input is a real recording)

ticks: 10; in state tracking 6, degraded 3, unknown 1
filter: state = all; selected ticks: 10

## By confidence (bins of 0.1)

| confidence | ticks | share | scored | correct | correct-aisle rate |
| --- | ---: | ---: | ---: | ---: | ---: |
| 0.2-0.3 | 2 | 0.200 | 1 | 0 | 0.000 |
| 0.3-0.4 | 2 | 0.200 | 2 | 1 | 0.500 |
| 0.6-0.7 | 5 | 0.500 | 5 | 4 | 0.800 |
| 0.7-0.8 | 1 | 0.100 | 0 | 0 | - |

## By spread (bins of 1 m)

| spread | ticks | share | scored | correct | correct-aisle rate |
| --- | ---: | ---: | ---: | ---: | ---: |
| 0-1 m | 1 | 0.111 | 0 | 0 | - |
| 1-2 m | 1 | 0.111 | 1 | 1 | 1.000 |
| 2-3 m | 3 | 0.333 | 3 | 3 | 1.000 |
| 3-4 m | 1 | 0.111 | 1 | 0 | 0.000 |
| 4-5 m | 1 | 0.111 | 1 | 0 | 0.000 |
| 5-6 m | 1 | 0.111 | 1 | 1 | 1.000 |
| 6-7 m | 1 | 0.111 | 1 | 0 | 0.000 |

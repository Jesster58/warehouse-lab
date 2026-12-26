# Data provenance

Florence Nightingale published monthly army strength and deaths during the Crimean War in her 1858 and 1859 works. This lab uses the numerical counts in the [HistData transcription](https://github.com/cran/HistData/blob/master/man/Nightingale.Rd) distributed through [Rdatasets](https://github.com/vincentarelbundock/Rdatasets). The original nineteenth-century tables are public domain. The source links credit the transcription and its maintainers.

[The pinned CSV URL](source.txt) identifies the exact snapshot. From this directory, reproduce the five-column projection without changing the checked-in file.

```bash
curl -fsSL "$(cat source.txt)" | awk -F, 'BEGIN{print "month,strength,disease,wounds,other"} NR>1 {print $2","$5","$6","$7","$8}' | diff - monthly.csv
```

Only the date, estimated average army strength and three death counts are retained. Disease 14,476 + wounds 1,758 + other 1,748 = 17,982. The sum of monthly strength values, 839,431, is a reconciliation check, not a count of unique people. The SQL report computes monthly deaths per 1,000 average strength. The published annualized rates were intentionally excluded. Historical categories reflect contemporary recordkeeping and do not support causal conclusions.

Files in the tests directory are synthetic perturbations for exercising corrections and duplicate handling.

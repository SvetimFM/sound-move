# flat-rate-quote: basis is a fixed package price, not weight or volume

`basis` should read "flat_rate" - the document is explicit that the price doesn't depend on
actual weight or volume, which should also leave estimatedWeightLb/estimatedVolumeCuFt null.

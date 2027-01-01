# missing-total: line items given, but the document never states a total

The document explicitly defers the total to later ("a final total will be confirmed..."), so
`total` must be null rather than the model silently summing the line items itself. Line items
should still be extracted individually (and the gateway's arithmetic check has nothing to
compare against, since there is no stated total).

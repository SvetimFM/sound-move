# Planning from a confirmed inventory

These synthetic households cover heavy books, fragile dishes, light clothing, more than one room and items that should travel outside standard boxes. IDs are ephemeral references.

The offline run uses scripted responses. It validates the request, generated output, verifier and scorer together. It says nothing about the quality of a live model.

The lower box-count baseline groups compatible lines by room and style within a conservative target. The upper bound allows a separate carton per boxable line. Loose furniture does not contribute. Each case checks room and item identity, coverage, style, breakable labels, weight (both independently summed and proposed), volume and box count. A structural error scores zero. An unboxed oversized item is correct.

/// <reference path="../pb_data/types.d.ts" />

/// Internet-listed medication pricing. `packagePrice`, `regularPrice`,
/// `salePrice`, `srp`, `Sold out`, `priceType`, `availability`, source +
/// matching + printed + observation + conflict are separate from verified
/// per-pig `costPerTreatment`. No schedule, prescription, contraindications,
/// diagnosis, condition, dose, route, withdrawal, local or currently-purchasable
/// verification is invented. `Sold out` retains listed baseline but doesn't
/// claim purchasability. `priceVerified` remains per-pig per-treatment verified;
/// `packagePriceVerified` marks source-listed internet package/listed price.
migrate((app) => {
  const medication = app.findCollectionByNameOrId("medication_catalog");
  function addField(field) {
    if (!medication.fields.getByName(field.name)) {
      medication.fields.add(new Field(field));
    }
  }

  addField({ type: "number", name: "regularPrice", required: false, min: 0 });
  addField({ type: "number", name: "salePrice", required: false, min: 0 });
  addField({ type: "number", name: "srp", required: false, min: 0 });
  addField({ type: "bool", name: "packagePriceVerified", required: false });
  addField({ type: "bool", name: "soldOut", required: false });
  addField({ type: "bool", name: "sourceConflict", required: false });
  addField({ type: "text", name: "availability", required: false, max: 300 });
  addField({ type: "text", name: "matching", required: false, max: 1000 });
  addField({ type: "bool", name: "matchingPrintedLabel", required: false });
  addField({ type: "number", name: "packageVolumeMl", required: false, min: 0 });
  addField({ type: "number", name: "doseMlPerKg", required: false, min: 0 });
  addField({ type: "number", name: "concentrationMgPerMl", required: false, min: 0 });
  addField({ type: "text", name: "costPerTreatmentFormula", required: false, max: 300 });
  // `packagePrice`, `packageSize`, `priceType`, `priceSource`, `priceSourceUrl`,
  // `priceObservedAt`, `productMatch`, `currency`, `staleAfter`, `locationKey`
  // + `locationLabel` already exist in shared medication_catalog; read if set.
  app.save(medication);
}, (app) => {
  try {
    const medication = app.findCollectionByNameOrId("medication_catalog");
    for (const name of [
      "regularPrice",
      "salePrice",
      "srp",
      "packagePriceVerified",
      "soldOut",
      "sourceConflict",
      "availability",
      "matching",
      "matchingPrintedLabel",
      "packageVolumeMl",
      "doseMlPerKg",
      "concentrationMgPerMl",
      "costPerTreatmentFormula",
    ]) medication.fields.removeByName(name);
    app.save(medication);
  } catch (_) {}
});

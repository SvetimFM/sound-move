// The app is called Sound Move and Homer is the helper inside it. The offline guide has no other
// name than Homer. So a few shared sentences name the product, and change on the way to the app.
export function inTheApp(swift, sentences) {
  return sentences.reduce((text, sentence) => {
    if (!sentence.includes("Homer") || !text.includes(sentence))
      throw new Error(`Not in the shared words any more: ${sentence}`);
    return text.replaceAll(sentence, sentence.replaceAll("Homer", "Sound Move"));
  }, swift);
}

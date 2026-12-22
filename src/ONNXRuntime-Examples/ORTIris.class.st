"
I hold a small model that tells the species of an iris flower from four measures in centimetres: the length and the width of its sepal, then the length and the width of its petal.

The model was trained in Python, by examples/iris/iris.py of my repository, on the Iris data set of R. A. Fisher (1936), which the UCI Machine Learning Repository publishes under the licence CC BY 4.0: https://doi.org/10.24432/C56C76

Example:

	ORTIris classify: #( #( 5.1 3.5 1.4 0.2 ) #( 6.7 3.0 5.2 2.3 ) ). ""#('setosa' 'virginica')""
"
Class {
	#name : 'ORTIris',
	#superclass : 'Object',
	#category : 'ONNXRuntime-Examples',
	#package : 'ONNXRuntime-Examples'
}

{ #category : 'examples' }
ORTIris class >> classify: flowers [
	"The species of each flower. A flower is an array of four measures."

	^ ORTSession
		  onBytes: self model
		  do: [ :session | (session evaluate: { ('flowers' -> flowers) } outputs: #( 'label' )) at: 'label' ]
]

{ #category : 'examples' }
ORTIris class >> model [
	"The bytes of examples/iris/iris.onnx."

	^ 'CAoSCHNrbDJvbm54GgYxLjIxLjAiB2FpLm9ubngoADI1VGhlIHNwZWNpZXMgb2YgaXJpcyBmbG93ZXJzLCBmcm9tIGZvdXIgbWVhc3VyZXMgaW4gY206zQQKcAoHZmxvd2VycxIIdmFyaWFibGUaBlNjYWxlciIGU2NhbGVyKh8KBm9mZnNldD0xCLxAPeOlQ0A9001yQD3n+5k/oAEGKh4KBXNjYWxlPV1jlj89NhwMQD2iMg8/PcArqT+gAQY6CmFpLm9ubngubWwKrwIKCHZhcmlhYmxlEgVsYWJlbBIScHJvYmFiaWxpdHlfdGVuc29yGhBMaW5lYXJDbGFzc2lmaWVyIhBMaW5lYXJDbGFzc2lmaWVyKjcKE2NsYXNzbGFiZWxzX3N0cmluZ3NKBnNldG9zYUoKdmVyc2ljb2xvckoJdmlyZ2luaWNhoAEIKk0KDGNvZWZmaWNpZW50cz3CDGe/PSoVmT8979nMvz3FoMW/PYuSqT49sUflvj2pA569PeYhSL89gEMSPz1+hj+/PSu61j8929gUQKABBioeCgppbnRlcmNlcHRzPWsShL49eEraPz3dRbm/oAEGKhIKC211bHRpX2NsYXNzGAGgAQIqHAoOcG9zdF90cmFuc2Zvcm0iB1NPRlRNQVigAQM6CmFpLm9ubngubWwKVgoScHJvYmFiaWxpdHlfdGVuc29yEg1wcm9iYWJpbGl0aWVzGgpOb3JtYWxpemVyIgpOb3JtYWxpemVyKg0KBG5vcm0iAkwxoAEDOgphaS5vbm54Lm1sEgRpcmlzWhcKB2Zsb3dlcnMSDAoKCAESBgoACgIIBGIRCgVsYWJlbBIICgYICBICCgBiHQoNcHJvYmFiaWxpdGllcxIMCgoIARIGCgAKAggDQg4KCmFpLm9ubngubWwQAUIECgAQFUIECgAQFQ=='
		  base64Decoded
]

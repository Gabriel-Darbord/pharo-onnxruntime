"
I hold a small model that tells the species of an iris flower from four measures in centimetres: the length and the width of its sepal, then the length and the width of its petal.

I hold it twice. The first one answers the probabilities in a tensor. The second one is what the converter of scikit-learn writes without any option: it answers a map for each flower, from the name of a species to its probability.

The models were trained in Python, by examples/iris/iris.py of my repository, on the Iris data set of R. A. Fisher (1936), which the UCI Machine Learning Repository publishes under the licence CC BY 4.0: https://doi.org/10.24432/C56C76

Example:

	ORTIris classify: #( #( 5.1 3.5 1.4 0.2 ) #( 6.7 3.0 5.2 2.3 ) ). ""#('setosa' 'virginica')""
	(ORTIris probabilitiesOf: #( #( 5.1 3.5 1.4 0.2 ) )) first at: 'setosa'. ""0.978097140789032""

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

{ #category : 'examples' }
ORTIris class >> modelWithZipMap [
	"The bytes of examples/iris/zipmap/strings.onnx."

	^ 'CAoSCHNrbDJvbm54GgYxLjIxLjAiB2FpLm9ubngoADJCVGhlIHNwZWNpZXMgb2YgaXJpcyBmbG93ZXJzLCB3aXRoIFppcE1hcCBhbmQgdGhlc2UgbGFiZWxzOiBzdHJpbmdzOoIGCnAKB2Zsb3dlcnMSCHZhcmlhYmxlGgZTY2FsZXIiBlNjYWxlciofCgZvZmZzZXQ9MQi8QD3jpUNAPdNNckA95/uZP6ABBioeCgVzY2FsZT1dY5Y/PTYcDEA9ojIPPz3AK6k/oAEGOgphaS5vbm54Lm1sCq8CCgh2YXJpYWJsZRIFbGFiZWwSEnByb2JhYmlsaXR5X3RlbnNvchoQTGluZWFyQ2xhc3NpZmllciIQTGluZWFyQ2xhc3NpZmllcio3ChNjbGFzc2xhYmVsc19zdHJpbmdzSgZzZXRvc2FKCnZlcnNpY29sb3JKCXZpcmdpbmljYaABCCpNCgxjb2VmZmljaWVudHM9wgxnvz0qFZk/Pe/ZzL89xaDFvz2Lkqk+PbFH5b49qQOevT3mIUi/PYBDEj89foY/vz0rutY/PdvYFECgAQYqHgoKaW50ZXJjZXB0cz1rEoS+PXhK2j893UW5v6ABBioSCgttdWx0aV9jbGFzcxgBoAECKhwKDnBvc3RfdHJhbnNmb3JtIgdTT0ZUTUFYoAEDOgphaS5vbm54Lm1sCisKBWxhYmVsEgxvdXRwdXRfbGFiZWwaCElkZW50aXR5IghJZGVudGl0eToAClYKEnByb2JhYmlsaXR5X3RlbnNvchINcHJvYmFiaWxpdGllcxoKTm9ybWFsaXplciIKTm9ybWFsaXplcioNCgRub3JtIgJMMaABAzoKYWkub25ueC5tbAp4Cg1wcm9iYWJpbGl0aWVzEhJvdXRwdXRfcHJvYmFiaWxpdHkaBlppcE1hcCIGWmlwTWFwKjcKE2NsYXNzbGFiZWxzX3N0cmluZ3NKBnNldG9zYUoKdmVyc2ljb2xvckoJdmlyZ2luaWNhoAEIOgphaS5vbm54Lm1sEgRpcmlzWhcKB2Zsb3dlcnMSDAoKCAESBgoACgIIBGIYCgxvdXRwdXRfbGFiZWwSCAoGCAgSAgoAYiQKEm91dHB1dF9wcm9iYWJpbGl0eRIOIgwKCioICAgSBAoCCAFCDgoKYWkub25ueC5tbBABQgQKABAV'
		  base64Decoded
]

{ #category : 'examples' }
ORTIris class >> probabilitiesOf: flowers [
	"The probability of each species, by its name, for each flower."

	^ ORTSession
		  onBytes: self modelWithZipMap
		  do: [ :session | (session evaluate: { ('flowers' -> flowers) } outputs: #( 'output_probability' )) at: 'output_probability' ]
]

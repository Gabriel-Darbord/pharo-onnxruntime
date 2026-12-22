"
I load the binding to ONNX Runtime. My groups:

- Core: the binding
- Examples: a small trained model, and what the documentation shows
- Development: what regenerates the function table from the C header
- Tests: the tests, with the packages that they need
- default: Core and Examples

Example:

	Metacello new
		baseline: 'ONNXRuntime';
		repository: 'github://Gabriel-Darbord/pharo-onnxruntime:main/src';
		load
"
Class {
	#name : 'BaselineOfONNXRuntime',
	#superclass : 'BaselineOf',
	#category : 'BaselineOfONNXRuntime',
	#package : 'BaselineOfONNXRuntime'
}

{ #category : 'baselines' }
BaselineOfONNXRuntime >> baseline: spec [

	<baseline>
	spec for: #common do: [
			spec
				package: 'ONNXRuntime';
				package: 'ONNXRuntime-Examples' with: [ spec requires: #( 'ONNXRuntime' ) ];
				package: 'ONNXRuntime-Development' with: [ spec requires: #( 'ONNXRuntime' ) ];
				package: 'ONNXRuntime-Tests' with: [ spec requires: #( 'ONNXRuntime' 'ONNXRuntime-Examples' 'ONNXRuntime-Development' ) ].
			spec
				group: 'Core' with: #( 'ONNXRuntime' );
				group: 'Examples' with: #( 'Core' 'ONNXRuntime-Examples' );
				group: 'Development' with: #( 'Core' 'ONNXRuntime-Development' );
				group: 'Tests' with: #( 'default' 'Development' 'ONNXRuntime-Tests' );
				group: 'default' with: #( 'Core' 'Examples' );
				group: 'all' with: #( 'default' 'Development' 'Tests' ) ]
]

"
I run a model without looking at the types of its outputs, so that a test can see what happens when a result turns out not to be a dense tensor.

Example:

	ORTUncheckedSession onBytes: ORTTestModels otherOutputs
"
Class {
	#name : 'ORTUncheckedSession',
	#superclass : 'ORTSession',
	#category : 'ONNXRuntime-Tests-Support',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Support'
}

{ #category : 'private' }
ORTUncheckedSession >> checkOutputs: names [
	"Let the model run."

	
]

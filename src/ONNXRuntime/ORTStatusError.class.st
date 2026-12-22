"
I am signaled when a function of ONNX Runtime answers a status, which is how it reports an error. The status itself is already released.

Example:

	[ ORTSession onBytes: #[ 1 2 3 ] ]
		on: ORTStatusError
		do: [ :error | error codeName ]. ""'ORT_INVALID_PROTOBUF'""

Instance variables:
- function: the name of the function that answered the status
- code: the number of the error, a value of the enumeration OrtErrorCode
- runtimeMessage: the message of ONNX Runtime
"
Class {
	#name : 'ORTStatusError',
	#superclass : 'ORTError',
	#instVars : [
		'function',
		'code',
		'runtimeMessage'
	],
	#category : 'ONNXRuntime-Errors',
	#package : 'ONNXRuntime',
	#tag : 'Errors'
}

{ #category : 'accessing' }
ORTStatusError >> code [

	^ code
]

{ #category : 'accessing' }
ORTStatusError >> codeName [
	"The name of my code in the C header, such as ORT_INVALID_ARGUMENT."

	^ (ORTApiDeclarations nameOf: code in: 'OrtErrorCode') ifNil: [ code printString ]
]

{ #category : 'accessing' }
ORTStatusError >> function [

	^ function
]

{ #category : 'initialization' }
ORTStatusError >> function: aFunctionName code: anInteger message: aString [

	function := aFunctionName.
	code := anInteger.
	runtimeMessage := aString
]

{ #category : 'accessing' }
ORTStatusError >> messageText [

	^ '{1} ({2}, {3}): {4}' format: {
			  function.
			  self codeName.
			  code.
			  runtimeMessage }
]

{ #category : 'accessing' }
ORTStatusError >> runtimeMessage [

	^ runtimeMessage
]

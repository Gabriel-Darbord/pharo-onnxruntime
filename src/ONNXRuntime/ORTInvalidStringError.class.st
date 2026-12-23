"
I am signaled when a model holds or answers a string that is not in UTF-8, as ONNX asks for. ONNX Runtime does not look at the content of a string. My bytes are the ones of the string.

Example:

	[ session evaluate: { 'x' -> #( 1 2 ) } ]
		on: ORTInvalidStringError
		do: [ :error | error bytes ]. ""#[255]""

Instance variables:
- bytes: a ByteArray
"
Class {
	#name : 'ORTInvalidStringError',
	#superclass : 'ORTError',
	#instVars : [
		'bytes'
	],
	#category : 'ONNXRuntime-Errors',
	#package : 'ONNXRuntime',
	#tag : 'Errors'
}

{ #category : 'decoding' }
ORTInvalidStringError class >> decode: aByteArray [
	"The string that these bytes are in UTF-8, or my error."

	^ self decode: aByteArray called: 'A string'
]

{ #category : 'decoding' }
ORTInvalidStringError class >> decode: aByteArray called: aName [
	"The same. The name begins the message, and says which string it is."

	^ [ aByteArray utf8Decoded ]
		  on: ZnCharacterEncodingError
		  do: [ :error |
				  self new
					  bytes: aByteArray;
					  signal: ('{1} is not in UTF-8: {2}.' format: {
									   aName.
									   (aByteArray printStringLimitedTo: 100) }) ]
]

{ #category : 'decoding' }
ORTInvalidStringError class >> decodeCString: anAddress [
	"The string at the address, which a null character ends."

	^ self decode: anAddress bytesFromCString
]

{ #category : 'accessing' }
ORTInvalidStringError >> bytes [
	"The bytes of the string, as the model has them."

	^ bytes
]

{ #category : 'initialization' }
ORTInvalidStringError >> bytes: aByteArray [

	bytes := aByteArray
]

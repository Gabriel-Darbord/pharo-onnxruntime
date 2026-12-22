"
I check the table of functions: its positions against a C program compiled from the header of the release, and what happens to the status that a function returns.
"
Class {
	#name : 'ORTFunctionTableTest',
	#superclass : 'ORTTestCase',
	#category : 'ONNXRuntime-Tests-Native',
	#package : 'ONNXRuntime-Tests',
	#tag : 'Native'
}

{ #category : 'private' }
ORTFunctionTableTest >> addPositionsOf: entries in: aStructure to: aCollection [

	entries keysAndValuesDo: [ :function :entry |
			aCollection add: ('{1} {2} {3}' format: {
						 aStructure.
						 function.
						 entry position }) ]
]

{ #category : 'private' }
ORTFunctionTableTest >> linesOf: aProgram compiledWith: includes [
	"What the program prints. The test is skipped when there is no C compiler."

	| directory source output |
	(LibC runCommand: 'cc --version > /dev/null 2>&1') = 0 ifFalse: [ self skipFor: 'There is no C compiler' ].
	directory := FileLocator temp asFileReference / UUID new asString.
	directory createDirectory.
	^ [
		  source := directory / 'positions.c'.
		  output := directory / 'positions.txt'.
		  source writeStreamDo: [ :stream | stream nextPutAll: (aProgram withLineEndings: String lf) ].
		  self
			  assert: (LibC runCommand: ('cc -I ''{1}'' -o ''{2}/positions'' ''{3}'' && ''{2}/positions'' > ''{4}''' format: {
							    includes fullName.
							    directory fullName.
							    source fullName.
							    output fullName }))
			  equals: 0.
		  output contents lines ] ensure: [ directory ensureDeleteAll ]
]

{ #category : 'private' }
ORTFunctionTableTest >> needHeaders [
	"The directory of the C headers, which the archives of the releases hold beside the directory of the library."

	| directory |
	directory := self needLibrary library file parent parent / 'include'.
	(directory / 'onnxruntime_c_api.h') exists ifFalse: [ self skipFor: 'There are no C headers in ' , directory fullName ].
	^ directory
]

{ #category : 'private' }
ORTFunctionTableTest >> programFor: lines [
	"A C program that prints the lines, with the numbers that its compiler finds."

	^ String streamContents: [ :stream |
			  stream nextPutAll: '#include <stddef.h>
#include <stdio.h>
#include "onnxruntime_c_api.h"
#define POSITION(structure, entry) printf("%s %s %d\n", #structure, #entry, (int)(offsetof(structure, entry) / sizeof(void*)));
#define VALUE(enumeration, name) printf("%s %s %d\n", #enumeration, #name, (int)name);
int main(void) {
printf("version is %d\n", ORT_API_VERSION);
'.
			  lines allButLast do: [ :line |
					  stream nextPutAll: (((line beginsWith: 'OrtApi')
							    ifTrue: [
									    'POSITION({1}, {2})
' ]
							    ifFalse: [
									    'VALUE({1}, {2})
' ]) format: line substrings) ].
			  stream nextPutAll: 'return 0; }
' ]
]

{ #category : 'tests' }
ORTFunctionTableTest >> testArgumentsAreCheckedBeforeTheCall [

	| runtime |
	runtime := self needLibrary.
	self should: [ runtime call: 'ReleaseStatus' with: #(  ) ] raise: ORTError.
	self should: [ runtime call: 'CreateSessionOptions' with: { (ByteArray new: 4) } ] raise: ORTError.
	self
		should: [
				runtime call: 'SetIntraOpNumThreads' with: {
						nil.
						(2 raisedTo: 31) } ]
		raise: ORTError.
	self should: [ runtime call: 'SetIntraOpNumThreads' with: { nil. 'two' } ] raise: ORTError
]

{ #category : 'tests' }
ORTFunctionTableTest >> testHeaderIsTheOneOfTheDeclarations [

	| header |
	header := self needHeaders / 'onnxruntime_c_api.h'.
	self
		assert: (SHA256 hashMessage: (header binaryReadStreamDo: [ :stream | stream upToEnd ])) hex
		equals: ORTApiDeclarations headerDigest
]

{ #category : 'tests' }
ORTFunctionTableTest >> testPositionsAndEnumerationsAreThoseOfTheCompiler [

	| directory expected |
	directory := self needHeaders.
	expected := OrderedCollection new.
	self addPositionsOf: ORTApiEntry api in: 'OrtApi' to: expected.
	self addPositionsOf: ORTApiEntry base in: 'OrtApiBase' to: expected.
	ORTApiDeclarations enumerations do: [ :enumeration |
			enumeration allButFirst groupsOf: 2 atATimeDo: [ :constant :value |
					expected add: ('{1} {2} {3}' format: {
								 enumeration first.
								 constant.
								 value }) ] ].
	expected add: 'version is ' , ORTApiDeclarations apiVersion asString.
	self assertCollection: (self linesOf: (self programFor: expected) compiledWith: directory) hasSameElements: expected
]

{ #category : 'tests' }
ORTFunctionTableTest >> testReadingTheHeaderAgainGivesTheSameEntries [

	| reader |
	reader := ORTHeaderReader readDirectory: self needHeaders.
	self assert: (reader declarationsOf: 'OrtApi') asArray equals: ORTApiDeclarations entries lines.
	self assert: (reader declarationsOf: 'OrtApiBase') asArray equals: ORTApiDeclarations baseEntries lines
]

{ #category : 'tests' }
ORTFunctionTableTest >> testStatusBecomesAnError [

	| runtime |
	runtime := self needLibrary.
	self
		should: [
				runtime addressFrom: [ :out |
						runtime call: 'CreateSessionFromArray' with: {
								runtime environment.
								#[ 1 2 3 ].
								3.
								nil.
								out } ] ]
		raise: ORTStatusError
		withExceptionDo: [ :error |
				self assert: error function equals: 'CreateSessionFromArray'.
				self assert: error codeName equals: 'ORT_INVALID_PROTOBUF'.
				self assert: error code equals: 7.
				self denyEmpty: error runtimeMessage.
				self assert: (error messageText includesSubstring: error runtimeMessage).
				self assert: (error messageText includesSubstring: 'ORT_INVALID_PROTOBUF') ]
]

{ #category : 'tests' }
ORTFunctionTableTest >> testUnknownFunctionIsAnError [

	| runtime |
	runtime := self needLibrary.
	self
		should: [ runtime call: 'NoSuchFunction' with: #(  ) ]
		raise: ORTError
		whoseDescriptionIncludes: 'NoSuchFunction'
		description: 'The error names the function'
]

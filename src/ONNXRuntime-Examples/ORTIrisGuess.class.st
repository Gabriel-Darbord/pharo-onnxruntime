"
I tell the species of an iris flower again each time that its measures change, as behind a window with four sliders. The image never waits for the model. When a new flower comes, nobody needs the answer for the one before it any more: I cancel that run, and its answer never comes late.

Example:

	guess := ORTIrisGuess do: [ :species | Transcript show: species; cr ].
	guess flower: #( 5.1 3.5 1.4 0.2 ).
	guess flower: #( 6.7 3.0 5.2 2.3 ). ""The transcript shows virginica, and setosa only when it came before this line""
	guess close

The block is evaluated in a process of its own. To change a window from there, use #defer: of its presenter.

Instance variables:
- session: the model of ORTIris
- action: a block that takes the name of a species
- run: the ORTRun for the last flower, or nil
"
Class {
	#name : 'ORTIrisGuess',
	#superclass : 'Object',
	#instVars : [
		'session',
		'action',
		'run'
	],
	#category : 'ONNXRuntime-Examples',
	#package : 'ONNXRuntime-Examples'
}

{ #category : 'instance creation' }
ORTIrisGuess class >> do: aBlock [
	"The block takes the species of the last flower."

	^ self new
		  action: aBlock;
		  yourself
]

{ #category : 'initialization' }
ORTIrisGuess >> action: aBlock [

	action := aBlock
]

{ #category : 'closing' }
ORTIrisGuess >> close [
	"Give up the last flower too."

	run ifNotNil: [ :last | last cancel ].
	run := nil.
	session close
]

{ #category : 'guessing' }
ORTIrisGuess >> flower: anArray [
	"The four measures of the flower, in centimetres. Answer the run at once."

	| current |
	run ifNotNil: [ :last | last cancel ].
	run := current := session evaluateAsync: { ('flowers' -> { anArray }) } outputs: #( 'label' ).
	[ self tell: current ] fork.
	^ current
]

{ #category : 'initialization' }
ORTIrisGuess >> initialize [

	super initialize.
	session := ORTSession onBytes: ORTIris model
]

{ #category : 'private' }
ORTIrisGuess >> tell: aRun [
	"A run that had ended when the next flower came could not be cancelled any more, so look whether it is still the last one."

	| labels |
	labels := [ aRun wait at: 'label' ]
		          on: ORTRunCancelledError
		          do: [ :error | ^ self ].
	aRun == run ifTrue: [ action value: labels first ]
]

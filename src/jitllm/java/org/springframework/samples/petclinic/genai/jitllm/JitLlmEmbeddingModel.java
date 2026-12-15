/*
 * Copyright 2012-2026 the original author or authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *      https://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

package org.springframework.samples.petclinic.genai.jitllm;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Path;
import java.util.ArrayList;
import java.util.List;

import org.beehive.jitllm.api.EmbeddingSession;
import org.beehive.jitllm.api.LocalModel;
import org.beehive.jitllm.api.LocalModels;
import org.beehive.jitllm.api.ModelOptions;
import org.beehive.jitllm.api.TextGenerationModel;
import org.beehive.jitllm.runtime.backend.BackendId;

import org.springframework.ai.document.Document;
import org.springframework.ai.embedding.Embedding;
import org.springframework.ai.embedding.EmbeddingModel;
import org.springframework.ai.embedding.EmbeddingRequest;
import org.springframework.ai.embedding.EmbeddingResponse;

/**
 * A Spring AI {@link EmbeddingModel} backed by jitLLM's {@link EmbeddingSession}, for an
 * embedding GGUF such as Qwen3-Embedding-0.6B. jitLLM's Spring AI starter provides the
 * chat model only; this is the embedding half, adapted from the jitLLM agent playground.
 */
public final class JitLlmEmbeddingModel implements EmbeddingModel, AutoCloseable {

	private final LocalModel model;

	private final EmbeddingSession session;

	public JitLlmEmbeddingModel(Path gguf, boolean onGpu) {
		try {
			ModelOptions.Builder options = ModelOptions.builder().contextLength(2048);
			if (!onGpu) {
				options.backend(BackendId.CPU);
			}
			this.model = LocalModels.load(gguf, options.build());
		}
		catch (IOException ex) {
			throw new UncheckedIOException("Cannot load the embedding model " + gguf, ex);
		}
		this.session = EmbeddingSession.open((TextGenerationModel) this.model);
	}

	@Override
	public synchronized EmbeddingResponse call(EmbeddingRequest request) {
		List<Embedding> embeddings = new ArrayList<>(request.getInstructions().size());
		for (String text : request.getInstructions()) {
			embeddings.add(new Embedding(this.session.embed(text), embeddings.size()));
		}
		return new EmbeddingResponse(embeddings);
	}

	@Override
	public float[] embed(Document document) {
		return call(new EmbeddingRequest(List.of(document.getText()), null)).getResult().getOutput();
	}

	@Override
	public int dimensions() {
		return this.session.dimension();
	}

	@Override
	public void close() {
		this.session.close();
		this.model.close();
	}

}

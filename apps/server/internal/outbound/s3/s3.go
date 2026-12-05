// @date 2026-11-06
// @file s3.go
// @brief File description.
// @project Ascension
// @author DimitriLaPoudre <lou.pellegrino@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
package s3

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"time"

	"github.com/Ascension-EIP/Ascension/apps/server/internal/setup/config"
	"github.com/aws/aws-sdk-go-v2/aws"
	"github.com/aws/aws-sdk-go-v2/credentials"
	"github.com/aws/aws-sdk-go-v2/service/s3"
	"github.com/aws/aws-sdk-go-v2/service/s3/types"
)

type S3Storage struct {
	client    *s3.Client
	presigner *s3.PresignClient
	cfg       config.StorageConfig
}

func New(cfg config.StorageConfig) (S3Storage, error) {
	httpClient := &http.Client{
		Timeout: 5 * time.Second,
	}

	client := s3.NewFromConfig(aws.Config{
		Region:      cfg.Region,
		Credentials: aws.NewCredentialsCache(credentials.NewStaticCredentialsProvider(cfg.AccessKeyID, cfg.SecretAccessKey, "")),
		HTTPClient:  httpClient,
	}, func(o *s3.Options) {
		o.BaseEndpoint = &cfg.Endpoint
		o.UsePathStyle = true
	})

	presigner := s3.NewPresignClient(client)

	storage := S3Storage{client: client, presigner: presigner, cfg: cfg}

	if err := storage.initBucket(); err != nil {
		return S3Storage{}, fmt.Errorf("init storage bucket: %w", err)
	}

	return storage, nil
}

func (s *S3Storage) initBucket() error {
	ctx := context.Background()

	if _, err := s.client.HeadBucket(ctx, &s3.HeadBucketInput{
		Bucket: &s.cfg.BucketName,
	}); err != nil {
		if _, ok := errors.AsType[*types.NotFound](err); ok {
			if _, err := s.client.CreateBucket(ctx, &s3.CreateBucketInput{
				Bucket: &s.cfg.BucketName,
			}); err != nil {
				return fmt.Errorf("create bucket: %w", err)
			}
		}
	}

	return nil
}
